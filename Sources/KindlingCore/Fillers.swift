import Foundation

/// The sounds people make while thinking: um, uh, er, ah, hmm, mm-hmm, aha.
/// Matched by shape, not from a list, so "ummm" and "uhhhh" go too.
enum Fillers {
    /// u(h)m, uh, er, erm, ah, aha, hm, mm, mm-hmm, eh, uh-huh. "Err" is a real word, so it stays.
    private static let shape = #"(?:u+h*m+|u+h+(?:-?h+u+h+)?|er|e+r+m+|a+h+(?:-?h?a+h*)?|h+m+|m{2,}|m+-?h+m+|e+h+)"#
    private static let whole = try! NSRegularExpression(pattern: "^" + shape + "$", options: .caseInsensitive)

    static func isFiller(_ word: String) -> Bool {
        whole.firstMatch(in: word, range: NSRange(word.startIndex..., in: word)) != nil
    }

    /// The same sound can be a real word: the ER, 5 mm, an aha moment, or quoted ("um").
    private static func isRealWord(_ words: [SpokenWord], _ i: Int) -> Bool {
        let w = words[i]
        if w.text == "ER" || w.text == "ERM" || w.lead.contains(where: { "\"“‘'".contains($0) }) { return true }
        if w.key == "mm", i > 0, words[i - 1].text.last?.isNumber == true { return true }
        return i + 1 < words.count && words[i + 1].key.hasPrefix("moment") && !w.pauses
    }

    /// Words a sentence can't end on. Thinking out loud after one of these makes the
    /// speech model end the sentence early: "the budget is. Um. About five hundred."
    static let neverLast: Set<String> = ["the", "a", "an", "and", "or", "my", "your", "our", "their"]
    /// These can end a sentence ("what it's for"), but not when an um follows.
    private static let rarelyLast: Set<String> = ["is", "are", "was", "were", "to", "of", "at", "for", "but", "because",
                                                  "that", "be", "will", "we"]

    /// "That's where we are. Um, now let's…": what follows the um is a sentence of its own.
    private static func opensThought(_ words: [SpokenWord], _ i: Int, after last: String) -> Bool {
        let openers: Set<String> = ["now", "then", "so", "but", "and", "or", "also", "okay", "ok", "well", "yes", "yeah", "no", "please", "thanks"]
        // "I want to. Uh, move it" is one thought, though "move" could open another.
        if last != "to", Clauses.imperatives.contains(words[i].key) { return true }
        return openers.contains(words[i].key) || Clauses.startsClause(words, at: i)
    }

    static func remove(from text: String) -> String {
        let words = SpokenWords.split(text)
        var out: [SpokenWord] = []
        /// An um was just taken out, so a sentence end before it may be false.
        var hesitated = false
        for (i, original) in words.enumerated() {
            var word = original
            if isFiller(word.text), !isRealWord(words, i) {
                hesitated = true
                guard !out.isEmpty else { continue }
                let last = out.count - 1
                // The commas around an um mark the pause, not the grammar.
                if out[last].trail == "," { out[last].trail = "" }
                // "We ship Friday, um." still ends the sentence.
                let ending = String(word.trail.filter { ".!?".contains($0) }.prefix(1))
                if out[last].trail.isEmpty, !ending.isEmpty, word.trail != "..." { out[last].trail = ending }
                out[last].breaks += word.breaks
                continue
            }
            if let last = out.last, last.breaks.isEmpty, last.trail == ".",
               last.text != "A", neverLast.contains(last.key)
                || (hesitated && rarelyLast.contains(last.key) && !opensThought(words, i, after: last.key)) {
                out[out.count - 1].trail = ""
                SpokenWords.lowercaseIfOrdinary(&word)
            }
            out.append(word)
            hesitated = false
        }
        return out == words ? text : SpokenWords.join(out)
    }
}
