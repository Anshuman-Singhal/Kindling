import Foundation

/// Fast, rule-based tidy-up of a raw transcript. Runs on every dictation,
/// with or without the AI model:
/// - takes out filler sounds (um, uh, er, ah, hmm…)
/// - collapses stutters ("the the" → "the")
/// - follows "scratch that" / "delete that": drops what came just before it
/// - turns "new line" and "new paragraph" into line breaks
/// - fixes spacing and capitals that the edits leave behind
public enum TextCleaner {
    static let fillers: Set<String> = ["um", "umm", "uh", "uhh", "uhm", "er", "erm", "ah", "ahh", "hmm", "hm", "mm", "mhm"]
    /// Words that are fine to say twice in a row.
    static let okToRepeat: Set<String> = ["had", "that", "is", "very", "really", "so", "no", "bye", "ha"]

    /// Longer phrases first, so "delete that last part" is taken whole.
    static let undoPhrases = ["scratch that last sentence", "delete that last sentence", "delete the last sentence",
                              "scratch that last part", "delete that last part",
                              "scratch that", "delete that", "strike that"]

    /// Spoken endings that mean "paste, then press Return".
    static let sendPhrases = ["send it", "send that", "press enter", "hit enter", "press return", "hit return"]

    /// Said on their own, these just press Return (to send what's already typed).
    /// "sent it" is a common mishearing, but only counts when it's all you said.
    static let sendAlone: Set<String> = ["send", "sent", "send it", "sent it", "send this", "send that",
                                          "send message", "send the message", "enter", "press enter",
                                          "hit enter", "press return", "hit return", "send it now"]

    /// Takes a trailing "send it" off the end, and says whether it was there.
    /// If "send it" is all you said, the text comes back empty with send = true.
    public static func takeSendCommand(_ raw: String) -> (text: String, send: Bool) {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = t.last, ".!?,".contains(last) { t.removeLast() }

        // Just the command, maybe with a filler or "okay"/"and" in front.
        let words = t.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty && !fillers.contains($0) }
        let lead: Set<String> = ["ok", "okay", "and", "then", "now", "please", "so"]
        let core = words.drop(while: { lead.contains($0) }).joined(separator: " ")
        if sendAlone.contains(core) { return ("", true) }

        if t.lowercased().hasSuffix(" now"), t.lowercased().hasSuffix("send it now") {
            t.removeLast(4)
        }
        let lower = t.lowercased()
        for phrase in sendPhrases where lower.hasSuffix(phrase) {
            let start = t.index(t.endIndex, offsetBy: -phrase.count)
            // Only a command said on its own counts: at the start, or right after a
            // comma or the end of a sentence. "Sounds good. Send it." sends;
            // "and I'll send it" or "descend it" don't.
            let before = t[..<start].trimmingCharacters(in: .whitespaces)
            if before.isEmpty || ",.!?".contains(before.last!) {
                var rest = String(t[..<start]).trimmingCharacters(in: .whitespaces)
                while let last = rest.last, ",".contains(last) { rest.removeLast() }
                return (rest, true)
            }
        }
        return (raw, false)
    }

    public static func clean(_ raw: String, thorough: Bool = false) -> String {
        var text = raw
        text = applyLineBreaks(text)
        text = removeFillers(text)
        text = applySlashes(text)
        if thorough {
            text = thoroughFixes(text)
            text = removeFillerPhrases(text)
        }
        text = applyUndo(text)
        text = collapseStutters(text)
        text = tidy(text)
        return text
    }

    // MARK: Steps

    static func applyLineBreaks(_ text: String) -> String {
        var t = text
        t = replace(t, #",?\s*\bnew paragraph\b[,.]?\s*"#, with: "\n\n")
        t = replace(t, #",?\s*\bnew line\b[,.]?\s*"#, with: "\n")
        return t
    }

    /// Thorough's plain fixes, used before the AI model and without it. Apple's small
    /// model can't untangle these reliably, so rules do: "decided, or proposed actually,"
    /// → "proposed", "where just where are we" → "where are we", "And so I did" → "I did".
    public static func thoroughFixes(_ text: String) -> String {
        var t = applyInlineSwaps(text)
        t = replace(t, #"\b([\p{L}']+)\s+(?:just|like)\s+\1\b"#, with: "$1")
        t = replace(t, #"(^|[.!?]\s+)and so\s+(?!on\b)"#, with: "$1")
        return t
    }

    static let wordPattern = #"[\p{L}\p{N}'’]+"#

    /// "X, or Y actually," means Y replaces X. Y is up to five words; X is the same
    /// number of words right before the comma, or starts at the nearest earlier copy
    /// of Y's first word ("the login page, or the signup page actually" → "the signup page").
    /// Stays inside one sentence.
    static func applyInlineSwaps(_ text: String) -> String {
        let word = wordPattern
        return swap(text, pattern: #",\s+or\s+((?:"# + word + #"\s+){0,4}?"# + word + #")\s+actually\b,?"#)
    }

    /// A quick take-back between commas swaps just the words before it, the way you
    /// meant it: "Let's meet Monday, scratch that, Tuesday" → "Let's meet Tuesday",
    /// "the launch is Monday, actually scratch that, the launch is Tuesday" → "the launch is Tuesday".
    /// The new words run to the end of the sentence. If it's unclear what they replace,
    /// it's left for `applyUndo`, which drops the sentence.
    static func applyInlineTakeBacks(_ text: String) -> String {
        let word = wordPattern
        return swap(text, pattern: #",\s+(?:(?:actually|wait|no),?\s+)*(?:scratch that|delete that|strike that),\s+((?:"#
                    + word + #"\s+){0,4}?"# + word + #")(?=\s*(?:[.!?\n]|$))"#,
                    twoWordAnchor: true, maxCountFallback: 2)
    }

    /// Replaces each match with its first group, starting the cut where the old words began.
    /// The old words start at the nearest earlier copy of the new words' first two words
    /// (if `twoWordAnchor`), else of the first word among the last six, else the same
    /// number of words back (only for up to `maxCountFallback` new words).
    static func swap(_ text: String, pattern: String, twoWordAnchor: Bool = false, maxCountFallback: Int = 5) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let wordRegex = try? NSRegularExpression(pattern: wordPattern) else { return text }
        var t = text as NSString
        var from = 0
        while let m = regex.firstMatch(in: t as String, range: NSRange(location: from, length: t.length - from)) {
            let replacement = t.substring(with: m.range(at: 1))
            let newWords = replacement.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
            let before = t.substring(to: m.range.location) as NSString
            let stop = before.rangeOfCharacter(from: CharacterSet(charactersIn: ".!?\n"), options: .backwards)
            let sentenceStart = stop.location == NSNotFound ? 0 : stop.location + 1
            let found = wordRegex.matches(in: t as String,
                                          range: NSRange(location: sentenceStart, length: m.range.location - sentenceStart))
            let lower = found.map { t.substring(with: $0.range).lowercased() }
            var cut: Int?
            if twoWordAnchor, newWords.count >= 2 {
                for i in stride(from: lower.count - 2, through: 0, by: -1)
                where lower[i] == newWords[0] && lower[i + 1] == newWords[1] {
                    cut = found[i].range.location
                    break
                }
            }
            if cut == nil, let first = newWords.first,
               let i = lower.indices.suffix(6).last(where: { lower[$0] == first }) {
                cut = found[i].range.location
            }
            if cut == nil, !newWords.isEmpty, newWords.count <= maxCountFallback, found.count >= newWords.count {
                cut = found[found.count - newWords.count].range.location
            }
            guard let cutAt = cut else {
                from = NSMaxRange(m.range)
                continue
            }
            t = t.replacingCharacters(in: NSRange(location: cutAt, length: NSMaxRange(m.range) - cutAt),
                                      with: replacement) as NSString
            from = cutAt + (replacement as NSString).length
        }
        return t as String
    }

    /// Thorough cleanup, without the AI model: only the safe cases, where the
    /// phrase is set off by commas or opens the sentence, so "what kind of car"
    /// and "I like it" are never touched.
    static func removeFillerPhrases(_ text: String) -> String {
        var t = text
        let phrases = "you know|i mean|kind of|sort of|basically|literally|like|i guess"
        // ", you know," inside a sentence.
        t = replace(t, #"(?i),\s*(?:"# + phrases + #")\s*,"#, with: ",")
        // "Yeah, " / "So, " / "Like, " / "Basically, " opening a sentence.
        t = replace(t, #"(?i)(^|[.!?]\s+)(?:yeah|so|okay so|ok so|like|basically|well)\s*,\s*"#, with: "$1")
        // ", you know." at the end of a sentence.
        t = replace(t, #"(?i),\s*(?:you know|i guess|basically)\s*([.!?])"#, with: "$1")
        return t
    }

    /// "N slash A" → "N/A", "and slash or" → "and/or", "A forward slash B" → "A/B".
    static func applySlashes(_ text: String) -> String {
        var t = replace(text, #"(?i)\bforward slash\b"#, with: "slash")
        // Repeat so chains like "a slash b slash c" all join.
        for _ in 0..<3 {
            t = replace(t, #"(?i)\b([\p{L}\p{N}]+)[ ,]+slash[ ,]+([\p{L}\p{N}]+)\b"#, with: "$1/$2")
        }
        // Single letters on both sides are an abbreviation: "n/a" → "N/A", "w/o" → "W/O".
        guard let letters = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}/])([\p{L}](?:/[\p{L}])+)(?![\p{L}\p{N}/])"#) else { return t }
        for match in letters.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let range = Range(match.range, in: t) else { continue }
            t.replaceSubrange(range, with: t[range].uppercased())
        }
        return t
    }

    static func removeFillers(_ text: String) -> String {
        let words = fillers.sorted { $0.count > $1.count }.joined(separator: "|")
        // A filler plus the comma or space around it, e.g. "So, um, I think" → "So, I think".
        return replace(text, #"(?i)(,\s*)?\b("# + words + #")\b[.,]?(?=\s|$|[.,!?])"#, with: "")
    }

    /// Only the spoken take-backs ("delete that last sentence", "scratch that"), applied
    /// the same way the live text box applies them. Smart Cleanup gets this text, not the
    /// raw transcript, so the pasted text matches what you saw: Apple's small model
    /// tends to keep the sentence you took back, or merge it with the next one.
    public static func applyTakeBacks(_ raw: String) -> String {
        tidy(applyUndo(raw))
    }

    /// "Send it Monday. Actually scratch that, send it Tuesday." → "Send it Tuesday."
    /// Drops the sentence right before the phrase, and the phrase itself.
    /// Only a command said on its own counts: at the start, or after a pause the
    /// transcript marks with . ! ? or a comma, and followed by one too (or the end).
    /// Said fluently inside a sentence ("I told it to delete that last sentence, and…")
    /// it's just words, and stays.
    static func applyUndo(_ text: String) -> String {
        var t = applyInlineTakeBacks(text)
        let pattern = "(?i)\\b(actually,?\\s+|wait,?\\s+|no,?\\s+)*(" + undoPhrases.joined(separator: "|")
            + ")\\b(?=[ \\t]*(?:[.,!?;:\\n]|$))[.,!?]?\\s*"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return t }
        var searchFrom = t.startIndex
        while let match = regex.firstMatch(in: t, range: NSRange(searchFrom..., in: t)),
              let range = Range(match.range, in: t) {
            let before = t[..<range.lowerBound]
            // Last character before the phrase, spaces aside.
            var end = before.endIndex
            while end > before.startIndex, " \t".contains(before[before.index(before: end)]) {
                end = before.index(before: end)
            }
            let last: Character? = end > before.startIndex ? before[before.index(before: end)] : nil
            // Mid-sentence: part of what you're saying, not a command.
            if let last, !".!?,;:\n".contains(last) {
                searchFrom = range.upperBound
                continue
            }
            // Back up to the end of the previous sentence.
            let bodyEnd = last.map { ".!?,".contains($0) } == true ? before.index(before: end) : end
            var cut = before.startIndex
            if let boundary = before[..<bodyEnd].lastIndex(where: { ".!?\n".contains($0) }) {
                cut = before.index(after: boundary)
            }
            let kept = String(t[..<cut])
            t = kept + " " + String(t[range.upperBound...])
            searchFrom = t.index(t.startIndex, offsetBy: kept.count)
        }
        return t
    }

    static func collapseStutters(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"(?i)\b(\w+)(\s+\1\b)+"#) else { return text }
        var t = text
        var offset = 0
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text), let word = Range(match.range(at: 1), in: text) else { continue }
            if okToRepeat.contains(text[word].lowercased()) { continue }
            let start = t.index(t.startIndex, offsetBy: text.distance(from: text.startIndex, to: whole.lowerBound) - offset)
            let end = t.index(start, offsetBy: text.distance(from: whole.lowerBound, to: whole.upperBound))
            t.replaceSubrange(start..<end, with: text[word])
            offset += text.distance(from: whole.lowerBound, to: whole.upperBound) - text[word].count
        }
        return t
    }

    static func tidy(_ text: String) -> String {
        var t = text
        t = replace(t, #"[ \t]+"#, with: " ")
        t = replace(t, #" +([,.!?;:])"#, with: "$1")
        t = replace(t, #"([,;:])(?:\s*[,;:])+"#, with: "$1")
        t = replace(t, #",\s*([.!?])"#, with: "$1")
        t = replace(t, #"^[\s,.;:]+"#, with: "")
        t = replace(t, #" *\n *"#, with: "\n")
        t = replace(t, #"\n{3,}"#, with: "\n\n")
        t = t.trimmingCharacters(in: .whitespaces)
        return capitalizeSentences(t)
    }

    static func capitalizeSentences(_ text: String) -> String {
        var result = ""
        var capNext = true
        for ch in text {
            if capNext, ch.isLetter {
                result.append(contentsOf: ch.uppercased())
                capNext = false
            } else {
                result.append(ch)
                if ".!?\n".contains(ch) { capNext = true }
                else if !ch.isWhitespace { capNext = false }
            }
        }
        return result
    }

    static func replace(_ text: String, _ pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
