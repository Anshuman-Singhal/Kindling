import Foundation

/// Screen Words: names, terms and code words that are already on your screen
/// come out spelled the way they appear there.
///
/// When you start dictating, Kindling reads the text around you (the field
/// you're typing in and the window it's in), keeps the unusual words, and
/// uses them to fix near-misses in what the speech model heard: "Erjan" becomes
/// "Arjun" when Arjun is in the thread, and "fetch user prefs" becomes
/// `fetchUserPrefs` when that's in the file. The words are kept in memory for
/// that one dictation only. Nothing is saved, and password fields and password
/// managers are never read.
public enum ScreenWords {
    /// At most this many words are kept from the screen.
    public static let maxTerms = 300
    /// At most this much screen text is read.
    public static let maxCharacters = 40_000

    // MARK: Where not to look

    /// Password managers and similar apps are never read, even outside a password field.
    static let skippedApps: Set<String> = [
        "com.1password.1password", "com.agilebits.onepassword7", "com.agilebits.onepassword-osx",
        "com.bitwarden.desktop", "com.apple.Passwords", "com.apple.keychainaccess",
        "com.dashlane.Dashlane", "com.dashlane.dashlanephonefinal", "com.lastpass.LastPass",
        "org.keepassxc.keepassxc", "in.sinew.Enpass-Desktop", "me.proton.pass.electron",
        "com.nordpass.macos.NordPass",
    ]

    public static func skips(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return skippedApps.contains(bundleID)
    }

    // MARK: Collecting words from the screen

    /// The unusual words in some screen text, most frequent first: code words
    /// (camelCase, PascalCase, snake_case, kebab-case), short all-caps acronyms,
    /// and capitalized words that aren't everyday words (usually names).
    /// Links, email addresses and anything that looks like a key or password are left out.
    public static func harvest(_ text: String, isCommon: (String) -> Bool = CommonWords.contains) -> [String] {
        let text = String(text.prefix(maxCharacters))
        var counts: [String: Int] = [:]
        var order: [String] = []
        for chunk in text.split(whereSeparator: { $0.isWhitespace }) {
            let chunk = String(chunk)
            if chunk.contains("://") || chunk.lowercased().hasPrefix("www.") || looksLikeEmail(chunk) || looksLikeSecret(chunk) {
                continue
            }
            for token in subTokens(chunk) where isWorthKeeping(token, isCommon: isCommon) {
                if counts[token] == nil { order.append(token) }
                counts[token, default: 0] += 1
            }
        }
        let ranked = order.enumerated().sorted { a, b in
            let ca = counts[a.element]!, cb = counts[b.element]!
            return ca != cb ? ca > cb : a.offset < b.offset
        }
        return Array(ranked.prefix(maxTerms).map(\.element))
    }

    /// Word-like pieces of a chunk: "AppDelegate.swift," gives "AppDelegate" and "swift".
    static func subTokens(_ chunk: String) -> [String] {
        var out: [String] = []
        var current = ""
        func flush() {
            var t = current
            while let last = t.last, "-_'’".contains(last) { t.removeLast() }
            for suffix in ["'s", "’s"] where t.hasSuffix(suffix) { t.removeLast(2) }
            if !t.isEmpty { out.append(t) }
            current = ""
        }
        for ch in chunk {
            if current.isEmpty {
                if ch.isLetter { current.append(ch) } else { continue }
            } else if ch.isLetter || ch.isNumber || "_-'’".contains(ch) {
                current.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return out
    }

    static func isWorthKeeping(_ t: String, isCommon: (String) -> Bool) -> Bool {
        guard t.count >= 2, t.count <= 40 else { return false }
        if isCode(t) { return t.count >= 4 && t.count <= 40 }
        if isAcronym(t) { return true }
        if isCapitalized(t) { return t.count >= 3 && !isCommon(t.lowercased()) }
        return false
    }

    /// camelCase, PascalCase with a hump, snake_case or kebab-case.
    public static func isCode(_ t: String) -> Bool {
        let chars = Array(t)
        if t.contains("_") {
            return chars.first?.isLetter == true && chars.contains { $0.isLetter } && !t.hasPrefix("_")
        }
        if t.contains("-") {
            let parts = t.split(separator: "-")
            return parts.count >= 2 && parts.allSatisfy { $0.count >= 2 && $0.allSatisfy { $0.isLowercase || $0.isNumber } }
                && parts.contains { $0.count >= 3 }
        }
        for i in 1..<chars.count where chars[i].isUppercase && (chars[i - 1].isLowercase || chars[i - 1].isNumber) {
            return true
        }
        return false
    }

    public static func isAcronym(_ t: String) -> Bool {
        let letters = t.filter(\.isLetter)
        return letters.count >= 2 && letters.count <= 6 && t.count <= 8
            && letters.allSatisfy(\.isUppercase) && t.allSatisfy { $0.isLetter || $0.isNumber }
    }

    static func isCapitalized(_ t: String) -> Bool {
        guard let first = t.first, first.isUppercase else { return false }
        return t.dropFirst().allSatisfy { $0.isLowercase || $0 == "'" || $0 == "’" }
    }

    static func looksLikeEmail(_ chunk: String) -> Bool {
        guard let at = chunk.firstIndex(of: "@"), at != chunk.startIndex else { return false }
        return chunk[at...].contains(".")
    }

    /// Long runs of mixed letters and digits are usually keys, tokens or passwords.
    static func looksLikeSecret(_ chunk: String) -> Bool {
        let digits = chunk.filter(\.isNumber).count
        let letters = chunk.filter(\.isLetter).count
        if chunk.count >= 16 && digits >= 2 && letters >= 4 { return true }
        if chunk.count > 24 && !chunk.contains(where: { "/.".contains($0) }) && digits >= 1 { return true }
        return false
    }

    // MARK: Fixing what was heard

    /// Fixes words in `text` to match words from the screen.
    ///
    /// - Words of three letters or fewer, numbers and everyday words are never changed.
    /// - Several spoken words become one screen word when they join up exactly
    ///   ("fetch user prefs" → fetchUserPrefs), if there are three or more of
    ///   them, or one of them is a longer word that isn't an everyday word.
    /// - One word becomes a screen word when it's the same word with other
    ///   capitals, sounds the same and is spelled within two letters of it
    ///   ("Erjan" → "Arjun"), or is a long word one letter off.
    /// - When two screen words sound the same, nothing is changed.
    /// - Words in `protected` (your own word list's "heard" phrases) are left for the word list.
    public static func apply(to text: String, terms: [String], protected: Set<String> = [],
                             isCommon: (String) -> Bool = CommonWords.contains) -> String {
        guard !terms.isEmpty, !text.isEmpty else { return text }

        var byKey: [String: String] = [:]
        var byPhonetic: [String: [String]] = [:]
        var singles: [(term: String, key: String)] = []
        for term in terms {
            let key = Self.key(term)
            guard key.count >= 2 else { continue }
            if byKey[key] == nil { byKey[key] = term } else { continue }
            if !isCode(term) && term.allSatisfy({ $0.isLetter || $0 == "'" || $0 == "’" }) {
                singles.append((term, key))
                byPhonetic[phonetic(key), default: []].append(term)
            }
        }

        let tokens = Token.split(text)
        var edits: [(Range<String.Index>, String)] = []
        var i = 0
        tokenLoop: while i < tokens.count {
            for n in stride(from: min(4, tokens.count - i), through: 1, by: -1) {
                let window = Array(tokens[i..<(i + n)])
                guard window.allSatisfy({ $0.isPlainWord && !protected.contains($0.core.lowercased()) }) else { continue }
                // No punctuation inside a run of words.
                if n > 1 {
                    if window.dropLast().contains(where: { !$0.trailing.isEmpty }) { continue }
                    if window.dropFirst().contains(where: { !$0.leading.isEmpty }) { continue }
                }
                guard let replacement = match(window, byKey: byKey, byPhonetic: byPhonetic, singles: singles, isCommon: isCommon) else { continue }
                let first = window.first!, last = window.last!
                edits.append((first.coreRange.lowerBound..<last.coreRange.upperBound, replacement))
                i += n
                continue tokenLoop
            }
            i += 1
        }

        var out = text
        for (range, replacement) in edits.reversed() { out.replaceSubrange(range, with: replacement) }
        return out
    }

    static func match(_ window: [Token], byKey: [String: String], byPhonetic: [String: [String]],
                      singles: [(term: String, key: String)], isCommon: (String) -> Bool) -> String? {
        let keys = window.map { $0.core.lowercased() }
        if window.count > 1 {
            let joined = keys.joined()
            guard let term = byKey[joined] else { return nil }
            guard window.count >= 3 || keys.contains(where: { $0.count >= 3 && !isCommon($0) }) else { return nil }
            return term
        }

        let word = window[0].core
        let lower = keys[0]
        guard lower.count >= 3, !isCommon(lower) else { return nil }
        if let term = byKey[lower] { return term == word ? nil : term }

        guard lower.count >= 5 else { return nil }
        let sound = phonetic(lower)
        let soundAlikes = byPhonetic[sound] ?? []
        // Two screen words that sound like this one: can't tell which you meant.
        if soundAlikes.count > 1 { return nil }

        var best: (term: String, distance: Int)?
        var tie = false
        for single in singles where abs(single.key.count - lower.count) <= 2 {
            let distance = CorrectionFinder.editDistance(Array(lower), Array(single.key))
            let longest = max(lower.count, single.key.count)
            let soundsSame = phonetic(single.key) == sound && distance <= 2 && Double(distance) <= 0.4 * Double(longest)
            let oneOff = longest >= 6 && distance == 1
            guard soundsSame || oneOff else { continue }
            if let b = best {
                if distance < b.distance { best = (single.term, distance); tie = false } else if distance == b.distance { tie = true }
            } else {
                best = (single.term, distance)
            }
        }
        guard let best, !tie else { return nil }
        return best.term
    }

    /// Letters and digits only, lowercased: "fetchUserPrefs" and "fetch user prefs" share a key.
    static func key(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// A rough sound key: consonant sounds only, so "Erjan" and "Arjun" match,
    /// and so do "Kaitlyn" and "Caitlin".
    static func phonetic(_ word: String) -> String {
        let s = Array(word.lowercased().filter { $0.isLetter })
        var out = ""
        var previous: Character?
        var i = 0
        func push(_ c: Character) {
            if previous != c { out.append(c) }
            previous = c
        }
        while i < s.count {
            let c = s[i]
            let next: Character? = i + 1 < s.count ? s[i + 1] : nil
            switch c {
            case "a", "e", "i", "o", "u", "y":
                previous = nil
            case "h", "w":
                break
            case "c":
                if next == "h" { push("x"); i += 1 } else if let n = next, "eiy".contains(n) { push("s") } else { push("k") }
            case "q": push("k")
            case "g":
                if let n = next, "eiy".contains(n) { push("j") } else { push("g") }
            case "p":
                if next == "h" { push("f"); i += 1 } else { push("p") }
            case "s":
                if next == "h" { push("x"); i += 1 } else { push("s") }
            case "t":
                if next == "h" { push("0"); i += 1 } else { push("t") }
            case "z": push("s")
            case "v": push("f")
            case "x": push("k"); push("s")
            default: push(c)
            }
            i += 1
        }
        return out
    }

    /// A word in the text with the punctuation around it.
    struct Token {
        let leading: Substring
        let core: Substring
        let trailing: Substring
        let coreRange: Range<String.Index>

        /// Only letters: numbers, contractions and symbols are never changed.
        var isPlainWord: Bool {
            !core.isEmpty && core.allSatisfy(\.isLetter)
        }

        static func split(_ text: String) -> [Token] {
            var tokens: [Token] = []
            var index = text.startIndex
            while index < text.endIndex {
                guard !text[index].isWhitespace else { index = text.index(after: index); continue }
                var end = index
                while end < text.endIndex, !text[end].isWhitespace { end = text.index(after: end) }
                let chunk = text[index..<end]
                var coreStart = chunk.startIndex
                while coreStart < chunk.endIndex, !(chunk[coreStart].isLetter || chunk[coreStart].isNumber) {
                    coreStart = chunk.index(after: coreStart)
                }
                var coreEnd = chunk.endIndex
                while coreEnd > coreStart {
                    let before = chunk.index(before: coreEnd)
                    if chunk[before].isLetter || chunk[before].isNumber { break }
                    coreEnd = before
                }
                // "Erjan's" → fix "Erjan", keep "'s".
                for suffix in ["'s", "’s"] where chunk[coreStart..<coreEnd].hasSuffix(suffix) {
                    coreEnd = chunk.index(coreEnd, offsetBy: -2)
                }
                tokens.append(Token(leading: chunk[chunk.startIndex..<coreStart],
                                    core: chunk[coreStart..<coreEnd],
                                    trailing: chunk[coreEnd..<chunk.endIndex],
                                    coreRange: coreStart..<coreEnd))
                index = end
            }
            return tokens
        }
    }
}
