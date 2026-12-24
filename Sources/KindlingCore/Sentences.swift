import Foundation

/// Thorough's sentence pass: turns a run of spoken words into well-formed sentences.
/// Runs before Apple's model, which tends to hand long rambling text back unchanged,
/// and on its own when the model isn't available. It only changes punctuation,
/// joining words and false starts, never the words that carry meaning.
enum Sentences {
    static func form(_ text: String) -> String {
        var words = SpokenWords.split(text)
        dropRepeatedPhrases(&words)
        dropOpeners(&words)
        splitSplices(&words)
        splitRunOns(&words)
        endSentences(&words)
        return SpokenWords.join(words)
    }

    /// "I want to I want to move it" → "I want to move it". Two to five words, said twice in a row.
    private static func dropRepeatedPhrases(_ words: inout [SpokenWord]) {
        var i = 0
        while i < words.count {
            let repeated = (2...5).reversed().first { n in
                guard i + 2 * n <= words.count else { return false }
                let first = words[i..<(i + n)], second = words[(i + n)..<(i + 2 * n)]
                // "over and over and over" is said on purpose, and so are digits.
                return first.map(\.key) == second.map(\.key) && !first.contains { $0.key == "and" || $0.endsSentence || SpokenWords.Kind.of($0.key) == .number }
                    && Set(first.map(\.key)).count == n
            }
            if let n = repeated { words.removeSubrange(i..<(i + n)) } else { i += 1 }
        }
    }

    /// Openers that add nothing: "So basically, the plan…", "Yeah so I…". Kept in front of words
    /// they belong to ("so far", "so that") and inside the text, where "so" means "therefore".
    private static func dropOpeners(_ words: inout [SpokenWord]) {
        let openers: Set<String> = ["so", "yeah", "basically", "okay", "ok", "well"]
        var n = 0
        while n < words.count, openers.contains(words[n].key), !words[n].endsSentence { n += 1 }
        // "Okay so. Let's start." was one breath, cut by an um. "Okay. Let's start." is an answer.
        if n < words.count - 1, words[n].key == "so", words[n].trail == "." { n += 1 }
        guard n > 0, n < words.count, words[n - 1].pauses || Clauses.startsClause(words, at: n) else { return }
        words.removeSubrange(0..<n)
    }

    /// "Thanks for the notes, the budget is due Monday" → two sentences.
    private static func splitSplices(_ words: inout [SpokenWord]) {
        for i in words.indices.dropFirst() where Clauses.isSplice(words, at: i) {
            let end = (words[i...].firstIndex { $0.endsSentence } ?? words.count - 1) + 1
            // Short beats read better together: "I came, I saw, I conquered."
            if i - Clauses.sentenceStart(words, before: i) >= 3, end - i >= 3 { words[i - 1].trail = "." }
        }
    }

    /// Longer than this, a sentence joined by "and" or "so" is a run-on.
    private static let runOnWords = 24
    private static let minPiece = 6

    /// "…and we shipped it and then I called Sam and he said…" → sentences, split where a new
    /// subject and verb start. Leaves alone anything leaning on "if", "when" or "because".
    private static func splitRunOns(_ words: inout [SpokenWord]) {
        var start = 0
        while start < words.count {
            let end = (words[start...].firstIndex { $0.endsSentence } ?? words.count - 1) + 1
            guard end - start > runOnWords, let at = joint(in: words, from: start, to: end) else { start = end; continue }
            // Keeps a closing quote or bracket.
            words[at - 1].trail = words[at - 1].trail.filter { $0 != "," } + "."
            // "and" only joins; "so", "but" and "then" say how the thoughts connect.
            if words[at].key == "and" { words.remove(at: at) }
            start = at
        }
    }

    private static func joint(in words: [SpokenWord], from start: Int, to end: Int) -> Int? {
        guard start + minPiece <= end - minPiece else { return nil }
        return ((start + minPiece)...(end - minPiece)).first { i in
            guard ["and", "so", "but"].contains(words[i].key), !words[i].pauses else { return false }
            let next = words[i + 1].key
            guard next == "if" || next == "when"
                    || Clauses.startsClause(words, at: next == "then" ? i + 2 : i + 1, before: end) else { return false }
            // "Sam and I are going" is one subject.
            if !words[i - 1].pauses, words[i - 1].text.first?.isUppercase == true, next == "i" { return false }
            if Fillers.neverLast.contains(words[i - 1].key) { return false }
            // "The app and the website are slow" is one subject too.
            if Clauses.determiners.contains(next), words[max(start, i - 3)..<(i - 1)].contains(where: { Clauses.determiners.contains($0.key) }) {
                return false
            }
            var clause = i - 1
            while clause > start, !words[clause - 1].pauses { clause -= 1 }
            return standsAlone(words, clause..<i)
        }
    }

    /// Whether the words before a joint make a full thought. "I left it because the shop was closed" does.
    /// "If you're free tomorrow" doesn't: it needs another subject and verb after the "if" clause.
    private static func standsAlone(_ words: [SpokenWord], _ range: Range<Int>) -> Bool {
        /// These follow a main clause without holding the sentence open.
        let trailing: Set<String> = ["because", "that", "what", "how", "why", "who", "which", "where"]
        guard let last = range.last(where: { Clauses.subordinators.contains(words[$0].key) }) else { return true }
        if trailing.contains(words[last].key), last > range.lowerBound,
           !Clauses.subordinators.contains(words[range.lowerBound].key) { return true }
        return (last..<range.upperBound).filter { Clauses.startsClause(words, at: $0, before: range.upperBound) }.count >= 2
    }

    /// A question asked as one gets its question mark, and a finished text ends like one.
    private static func endSentences(_ words: inout [SpokenWord]) {
        guard !words.isEmpty else { return }
        let last = words.count - 1
        // A list or a letter set out in lines keeps its own endings.
        let oneParagraph = !words.contains { !$0.breaks.isEmpty }
        if words.count >= 5, oneParagraph, !words[last].pauses, !TakeBacks.dangling.contains(words[last].key) { words[last].trail = "." }
        var start = 0
        for i in words.indices where words[i].endsSentence {
            if words[i].trail == ".", i - start >= 3, isQuestion(words, from: start, to: i) { words[i].trail = "?" }
            start = i + 1
        }
    }

    private static func isQuestion(_ words: [SpokenWord], from i: Int, to end: Int) -> Bool {
        let asking: Set<String> = ["can", "could", "would", "will", "do", "does", "did", "are", "is", "have", "has"]
        // "Do it again" and "Have it return an error" are instructions.
        if ["do", "have"].contains(words[i].key), words[i + 1].key == "it" { return false }
        // "Can you fix this, it keeps crashing." ends on a statement.
        if (i..<end).contains(where: { words[$0].trail == "," && Clauses.startsClause(words, at: $0 + 1) }) { return false }
        return asking.contains(words[i].key) && Clauses.subjectPronouns.contains(words[i + 1].key)
    }
}
