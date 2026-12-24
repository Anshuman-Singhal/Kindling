import Foundation

/// One dictated word with the punctuation around it, so rules can ask "what word
/// is this?" and "did the speaker pause here?" separately.
struct SpokenWord: Equatable {
    /// Opening quotes, brackets or a list dash.
    var lead: String
    /// The word as written: "Monday", "$5,000", "N/A".
    var text: String { didSet { key = Self.key(for: text) } }
    /// Punctuation right after it: ",", ".", "?".
    var trail: String
    /// Line breaks after it, from a spoken "new line".
    var breaks: String
    /// The word in lowercase with plain apostrophes, for matching.
    private(set) var key: String

    init(lead: String = "", text: String, trail: String = "", breaks: String = "") {
        self.lead = lead
        self.text = text
        self.trail = trail
        self.breaks = breaks
        key = Self.key(for: text)
    }

    private static func key(for text: String) -> String {
        text.lowercased().replacingOccurrences(of: "’", with: "'")
    }

    /// The transcript marks a pause after this word.
    var pauses: Bool { !trail.isEmpty || !breaks.isEmpty }
    /// The sentence ends with this word.
    var endsSentence: Bool {
        !breaks.isEmpty || (trail.contains { ".!?…".contains($0) } && !(trail == "." && Self.abbreviations.contains(key)))
    }
    private static let abbreviations: Set<String> = ["dr", "mr", "mrs", "ms", "prof", "st", "vs", "e.g", "i.e"]
}

enum SpokenWords {
    private static let trailing: Set<Character> = [".", ",", "!", "?", ";", ":", "…", "\"", "”", "’", "'", ")", "]", "-", "–", "—"]
    private static let leading: Set<Character> = ["\"", "“", "‘", "'", "(", "["]

    static func split(_ text: String) -> [SpokenWord] {
        var words: [SpokenWord] = []
        var lead = ""
        var chunk = ""
        func close() {
            guard !chunk.isEmpty else { return }
            defer { chunk = "" }
            guard chunk.contains(where: { !trailing.contains($0) && !leading.contains($0) }) else {
                // A dash or dots standing alone belong to the word before, or open a line of a list.
                if let last = words.last, last.breaks.isEmpty { words[words.count - 1].trail += " " + chunk } else { lead += chunk + " " }
                return
            }
            let opening = chunk.prefix { leading.contains($0) }
            var body = chunk.dropFirst(opening.count)
            var trail = ""
            while let last = body.last, trailing.contains(last) { trail = String(last) + trail; body.removeLast() }
            words.append(SpokenWord(lead: lead + opening, text: String(body), trail: trail))
            lead = ""
        }
        for c in text {
            if c.isNewline {
                close()
                if words.isEmpty { continue }
                words[words.count - 1].breaks.append(c)
            } else if c.isWhitespace {
                close()
            } else {
                chunk.append(c)
            }
        }
        close()
        return words
    }

    static func join(_ words: [SpokenWord]) -> String {
        var out = ""
        for (i, w) in words.enumerated() {
            out += w.lead + w.text + w.trail
            out += w.breaks.isEmpty ? (i + 1 < words.count ? " " : "") : w.breaks
        }
        return out
    }

    /// The phrase starts at `i`, said in one breath: nothing but spaces between its words.
    static func matches(_ phrase: [String], in words: [SpokenWord], at i: Int) -> Bool {
        guard i >= 0, i + phrase.count <= words.count else { return false }
        for (k, p) in phrase.enumerated() {
            if words[i + k].key != p { return false }
            if k + 1 < phrase.count, words[i + k].pauses { return false }
        }
        return true
    }

    /// How many words the longest matching phrase takes, or nil.
    static func longest(_ phrases: [[String]], in words: [SpokenWord], at i: Int) -> Int? {
        phrases.filter { matches($0, in: words, at: i) }.map(\.count).max()
    }

    /// Lowercases a word that no longer opens a sentence, unless it might be a name.
    static func lowercaseIfOrdinary(_ word: inout SpokenWord) {
        let key = word.key
        guard key != "i", !key.hasPrefix("i'"), CommonWords.contains(key) || numberWords.contains(key),
              Kind.of(key) == nil || numberWords.contains(key) else { return }
        word.text = key
    }

    /// Words that can be swapped like for like: "Monday, actually Tuesday".
    enum Kind { case weekday, month, day, number
        static func of(_ key: String) -> Kind? {
            if weekdays.contains(key) { return .weekday }
            if months.contains(key) { return .month }
            if days.contains(key) { return .day }
            if numberWords.contains(key) { return .number }
            guard let first = key.first, first.isNumber || first == "$" else { return nil }
            if key.range(of: #"^\$?\d[\d,:.]*(%|am|pm)?$"#, options: .regularExpression) != nil { return .number }
            return nil
        }
    }

    private static let weekdays: Set<String> = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    /// "May" is left out: it's a verb far more often.
    private static let months: Set<String> = ["january", "february", "march", "april", "june", "july", "august",
                                              "september", "october", "november", "december"]
    private static let days: Set<String> = ["today", "tomorrow", "tonight", "yesterday"]
    static let numberWords: Set<String> = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                                           "eleven", "twelve", "fifteen", "twenty", "thirty", "forty", "fifty", "sixty",
                                           "seventy", "eighty", "ninety"]
}
