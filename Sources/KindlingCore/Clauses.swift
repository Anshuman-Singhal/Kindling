import Foundation

/// Where one spoken thought ends and the next begins. At a normal pace the speech model
/// often puts only a comma between two sentences ("Thanks for the notes, the budget is due
/// Monday"), so a comma followed by a new subject and verb counts as a boundary too.
enum Clauses {
    static let subjectPronouns: Set<String> = ["i", "we", "you", "he", "she", "they", "it", "there"]
    static let determiners: Set<String> = ["the", "my", "our", "your", "his", "her", "their", "this", "these", "those",
                                                   "a", "an", "every", "everyone", "everything", "someone", "nobody"]
    /// These stand as a subject by themselves: "this is", "everyone brings".
    private static let soleSubjects: Set<String> = ["this", "these", "those", "everyone", "everything", "someone", "nobody"]
    static let verbs: Set<String> = [
        "is", "are", "was", "were", "am", "isn't", "aren't", "wasn't", "weren't", "has", "have", "had", "haven't", "hasn't", "hadn't",
        "will", "won't", "would", "wouldn't", "can", "can't", "cannot", "could", "couldn't", "should", "shouldn't", "must", "might", "may",
        "do", "does", "did", "don't", "doesn't", "didn't", "need", "needs", "want", "wants", "think", "thinks", "know", "knows",
        "go", "goes", "went", "get", "gets", "got", "make", "makes", "made", "take", "takes", "took", "see", "saw", "say", "says", "said",
        "ship", "ships", "start", "starts", "move", "moves", "work", "works", "look", "looks", "like", "likes", "love", "loves",
        "feel", "feels", "felt", "keep", "keeps", "kept", "run", "runs", "ran", "send", "sent", "come", "comes", "came",
        "meet", "meets", "met", "rest", "party", "leave", "leaves", "left", "found", "find", "told", "gave", "seems", "really", "just", "also",
    ]
    private static let contractions = ["'m", "'re", "'ll", "'ve", "'d", "'s"]
    /// A clause that opens with one of these leans on the next one: "If it rains, we'll stay in."
    static let subordinators: Set<String> = [
        "if", "when", "while", "after", "before", "since", "because", "although", "though", "unless", "until", "once", "as",
        "whenever", "wherever", "where", "whether", "even", "given", "whatever", "what", "how", "why", "which", "who", "that",
    ]
    /// "She said, we…", "The good news is, we…": the next words finish this thought.
    private static let unfinished: Set<String> = ["say", "says", "said", "think", "know", "mean", "guess", "believe", "hope", "told", "ask",
                                                  "asked", "is", "are", "was", "were", "that", "like"]
    /// "It's good, I think": an aside, not a new sentence.
    private static let asideVerbs: Set<String> = ["think", "guess", "mean", "know", "believe", "hope", "suppose", "said"]

    /// A subject and its verb start at `i`: "we should", "the budget is", "it's", "let's".
    static func startsClause(_ words: [SpokenWord], at i: Int, before end: Int? = nil, generous: Bool = false) -> Bool {
        let end = end ?? words.count
        guard i < end else { return false }
        let first = words[i].key
        if first == "let's" || first == "that's" { return true }
        for c in contractions where first.hasSuffix(c) {
            return subjectPronouns.contains(String(first.dropLast(c.count)))
        }
        if words[i].pauses { return false }
        if subjectPronouns.contains(first) {
            return i + 1 < end && (verbs.contains(words[i + 1].key) || isPastTense(words[i + 1].key))
        }
        // A name: "Sam is bringing drinks".
        if let c = words[i].text.first, c.isUppercase, !determiners.contains(first), SpokenWords.Kind.of(first) == nil,
           i + 1 < end, finiteAfterNoun(words[i + 1].key), !subordinators.contains(first), !leanOpeners.contains(first) { return true }
        guard determiners.contains(first) else { return false }
        for j in (i + 1)..<max(i + 1, min(end, i + 5)) {
            let key = words[j].key
            // The noun comes first, so "my like" isn't a clause.
            if j > i + 1 || soleSubjects.contains(first), finiteAfterNoun(key) { return true }
            if generous, j > i + 1, looksLikeVerb(words, at: j, before: end) { return true }
            // "the last time we met" is not "the … met".
            if words[j].pauses || subordinators.contains(key) || subjectPronouns.contains(key) { return false }
        }
        return false
    }

    private static func finiteAfterNoun(_ key: String) -> Bool {
        (verbs.contains(key) && !["work", "look", "party", "rest", "start", "move", "like", "run", "just", "really", "also", "left"].contains(key))
            || isPastTense(key)
    }

    /// "My flight lands at six": a word on -s after the noun, with the rest of the thought behind it. Could also be
    /// a plural ("the new slides for the deck"), so it only counts where a wrong guess keeps more of your words.
    private static func looksLikeVerb(_ words: [SpokenWord], at j: Int, before end: Int) -> Bool {
        let key = words[j].key
        guard key.count > 3, key.hasSuffix("s"), !key.hasSuffix("ss"), !key.hasSuffix("'s"), !words[j].pauses, j + 1 < end else { return false }
        return leanOpeners.contains(words[j + 1].key) || determiners.contains(words[j + 1].key)
    }

    private static func isPastTense(_ key: String) -> Bool { key.count > 4 && key.hasSuffix("ed") }

    /// Two sentences joined by just a comma: a finished thought before `i`, a new one from it.
    static func isSplice(_ words: [SpokenWord], at i: Int, generous: Bool = false) -> Bool {
        guard i > 0, i < words.count, words[i - 1].trail == ",", words[i - 1].breaks.isEmpty else { return false }
        let start = words[i].key == "then" ? i + 1 : i
        guard startsClause(words, at: start, generous: generous), !unfinished.contains(words[i - 1].key) else { return false }
        // "It's good, I think."
        let length = (words[i...].firstIndex { $0.pauses } ?? words.count - 1) - i + 1
        if length < 3 || (start + 1 < words.count && asideVerbs.contains(words[start + 1].key) && words[start].key == "i" && length < 5) { return false }
        // Look back through the comma-separated pieces for the one that carries the thought.
        var end = i
        while end > 0 {
            var from = end - 1
            while from > 0, !words[from - 1].pauses { from -= 1 }
            if let complete = isThought(words, from..<end) { return complete }
            if from == 0 || words[from - 1].endsSentence { return false }
            end = from
        }
        return false
    }

    /// Whether one comma-separated piece is a sentence by itself. Nil for a bare fragment ("milk",
    /// "last night"), which leaves the answer to the piece before it.
    private static func isThought(_ words: [SpokenWord], _ piece: Range<Int>) -> Bool? {
        let first = words[piece.lowerBound].key
        let second = piece.count > 1 ? words[piece.lowerBound + 1].key : ""
        if piece.count == 1 || subordinators.contains(first) || leaning.contains(first) || first.hasSuffix("ing")
            || second == "that" || (first == "thanks" && second == "to") { return false }
        if imperatives.contains(first) { return true }
        // "The last time we met" has a clause inside but isn't one.
        if determiners.contains(first) { return startsClause(words, at: piece.lowerBound, before: piece.upperBound) ? true : nil }
        return piece.contains { startsClause(words, at: $0, before: piece.upperBound) } ? true : nil
    }

    /// "Based on what we know, …", "Had I known, …": these lean on the words after the comma.
    private static let leaning: Set<String> = ["based", "compared", "regardless", "not", "had", "despite", "except", "besides", "rather", "just"]
    /// Openers of a sentence without a subject: "Thanks for the notes", "Send it to Priya".
    private static let imperatives: Set<String> = [
        "thanks", "thank", "please", "send", "tell", "call", "bring", "make", "let", "check", "look", "ask", "remember", "pack", "meet", "get",
        "take", "give", "keep", "add", "run", "open", "go", "email", "text", "write", "read", "book", "buy", "pick", "put", "try", "find",
        "set", "move", "finish", "start", "use", "update", "fix", "push",
    ]

    /// "On Monday, we ship": an opener for the next words, not a sentence of its own.
    static let leanOpeners: Set<String> = [
        "in", "on", "at", "by", "for", "from", "with", "without", "during", "under", "over", "to", "like", "also", "however", "so", "well", "hey", "hi",
        "yes", "no", "yeah", "okay", "ok", "actually", "honestly", "basically", "finally", "first", "next", "now", "today", "tomorrow",
        "maybe", "hopefully", "eventually", "meanwhile", "instead", "and", "but", "or", "then", "one", "last", "this", "another",
    ]

    /// Where the sentence holding the word before `end` begins. Take-backs cut from here, so when it's
    /// unclear whether a comma joins two sentences, this picks the shorter one: better to leave a few
    /// words you meant to drop than to drop some you meant to keep.
    static func sentenceStart(_ words: [SpokenWord], before end: Int) -> Int {
        guard end > 0 else { return 0 }
        var i = end - 1
        while i > 0, !words[i - 1].endsSentence, !isSplice(words, at: i, generous: true) { i -= 1 }
        return i
    }
}
