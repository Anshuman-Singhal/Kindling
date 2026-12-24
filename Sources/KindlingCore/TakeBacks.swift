import Foundation

/// Spoken take-backs: "delete that last sentence", "scratch that", "delete the word really",
/// "Monday, actually Tuesday".
///
/// Whether the words are a command is decided by the words around them, not by how long you
/// paused. "I told him to delete that last sentence" is talking about deleting, because "to"
/// leads into it; "…at noon delete that last sentence we moved it" is a command, because
/// nothing does. The live text box, the pasted text and both cleanup levels all use this.
enum TakeBacks {
    static func apply(to text: String) -> String {
        var words = SpokenWords.split(text)
        var i = 0
        while i < words.count {
            if let next = swapLikeForLike(&words, at: i) ?? run(&words, at: i) {
                i = next
            } else {
                i += 1
            }
        }
        return SpokenWords.join(words)
    }

    // MARK: What a command looks like

    private enum Target: Equatable {
        /// "scratch that": the words before it, or the sentence.
        case that
        case sentences(Int)
        case paragraph
        case words(Int)
        /// "delete the word really", "delete that bread".
        case named([String])
        /// "delete the part about the notebook".
        case partAbout([String])
    }

    private struct Command {
        /// First word after the command.
        var end: Int
        var target: Target
        var verb: String
    }

    private static func phrases(_ list: String...) -> [[String]] { list.map { $0.components(separatedBy: " ") } }

    /// Said on the way into a command, and removed with it.
    private static let leadIns = phrases("actually", "wait", "no", "oh", "oops", "sorry", "okay", "ok", "please", "well", "alright",
                                         "never mind", "nevermind", "hold on", "on second thought", "you know what", "my bad", "hey kindling")
    private static let verbs = phrases("delete", "scratch", "strike", "erase", "remove", "undo", "cut", "take out", "get rid of", "cross out")
    private static let tails = phrases("please", "i said", "i just said", "that i said", "that i just said")
    private static let sentenceUnits: Set<String> = ["sentence", "sentences", "part", "parts", "bit", "line", "lines", "thing", "phrase",
                                                     "statement", "clause"]
    private static let counts = ["one": 1, "two": 2, "couple": 2, "three": 3, "few": 3, "four": 4, "five": 5,
                                 "2": 2, "3": 3, "4": 4, "5": 5]

    /// Reads a command that starts exactly at `i` (lead-ins included). Only its wording, not yet whether it was meant.
    private static func command(in words: [SpokenWord], at i: Int) -> Command? {
        var j = i
        while let n = SpokenWords.longest(leadIns, in: words, at: j) { j += n }
        // "take that last part out"
        if SpokenWords.matches(["take"], in: words, at: j), !words[j].pauses,
           let object = object(in: words, at: j + 1, verb: "take", commandStart: i), !words[object.end - 1].pauses,
           object.end < words.count, ["out", "back"].contains(words[object.end].key) {
            return withTail(Command(end: object.end + 1, target: object.target, verb: "take"), words)
        }
        guard let n = SpokenWords.longest(verbs, in: words, at: j) else { return nil }
        let verb = words[j].key
        // The speech model sometimes hears "scratch. That".
        if words[j + n - 1].pauses, verb != "scratch" { return nil }
        guard let found = object(in: words, at: j + n, verb: verb, commandStart: i) else { return nil }
        return withTail(found, words)
    }

    private static func withTail(_ command: Command, _ words: [SpokenWord]) -> Command {
        guard !words[command.end - 1].pauses, let n = SpokenWords.longest(tails, in: words, at: command.end) else { return command }
        var c = command
        c.end += n
        return c
    }

    /// What to take back, read from `start`. `commandStart` is where the whole command began, so
    /// words it names are looked up before it.
    private static func object(in words: [SpokenWord], at start: Int, verb: String, commandStart: Int) -> Command? {
        guard start < words.count else { return nil }
        var j = start
        /// The next word, as long as there was no pause before it.
        func next() -> String? { j < words.count && (j == start || !words[j - 1].pauses) ? words[j].key : nil }

        var determiner: String?
        if let w = next(), ["that", "the", "this", "my", "those", "these"].contains(w) { determiner = w; j += 1 }
        let afterDeterminer = j

        // "[that] [whole] [last] [two] sentence(s)"
        if let w = next(), ["whole", "entire", "very"].contains(w) { j += 1 }
        var last = false
        if let w = next(), ["last", "previous", "final"].contains(w) { last = true; j += 1 }
        var count = 1
        if let w = next(), let n = counts[w], j + 1 < words.count { count = n; j += 1 }
        if next() == "of", count == 2 { j += 1 }
        if let unit = next() {
            let pointed = last || determiner == "that" || determiner == "this" || determiner == "those"
            // "delete that line" is as likely about a line of code, so these need "last".
            let vague = ["thing", "line", "lines", "clause", "statement"].contains(unit)
            if sentenceUnits.contains(unit), pointed, !vague || last { return Command(end: j + 1, target: .sentences(count), verb: verb) }
            if unit == "word" || unit == "words", pointed { return Command(end: j + 1, target: .words(count), verb: verb) }
            if unit == "paragraph", pointed { return Command(end: j + 1, target: .paragraph, verb: verb) }
        }

        // "the word really", "the part about the notebook"
        j = afterDeterminer
        if let w = next(), determiner == "the" || determiner == "that" {
            if w == "word" || w == "words" || w == "phrase", let name = name(in: words, from: j + 1) {
                return Command(end: j + 1 + name.count, target: .named(name), verb: verb)
            }
            if w == "part" || w == "bit", j + 1 < words.count, words[j + 1].key == "about", let name = name(in: words, from: j + 2) {
                // "the umbrella" also finds "the blue umbrella".
                let bare = name.count > 1 && ["the", "that", "my", "a"].contains(name[0]) ? Array(name.dropFirst()) : name
                return Command(end: j + 2 + name.count, target: .partAbout(bare), verb: verb)
            }
        }

        // "that umbrella part", "that bread", "at noon"
        if determiner == nil || determiner == "that", let name = name(in: words, from: afterDeterminer) {
            if determiner == "that", name.count > 1, name.last == "part" || name.last == "bit" {
                return Command(end: afterDeterminer + name.count, target: .partAbout(Array(name.dropLast())), verb: verb)
            }
            if isEcho(name, in: words, before: commandStart) {
                return Command(end: afterDeterminer + name.count, target: .named(name), verb: verb)
            }
        }
        // Just "that".
        if determiner == "that", verb != "cut" { return Command(end: afterDeterminer, target: .that, verb: verb) }
        return nil
    }

    /// The words from `i` to the next pause, up to four of them.
    private static func name(in words: [SpokenWord], from i: Int) -> [String]? {
        guard i < words.count, i == 0 || !words[i - 1].pauses else { return nil }
        let end = (words[i...].firstIndex { $0.pauses } ?? words.count - 1) + 1
        return end - i <= 4 ? words[i..<end].map(\.key) : nil
    }

    /// "Eggs, milk and bread. Delete that bread" repeats words you just said, so they go. "There's an
    /// old function here. Delete that function" is about a real function: it was introduced
    /// with "an", so it stays an instruction.
    private static func isEcho(_ name: [String], in words: [SpokenWord], before command: Int) -> Bool {
        guard let at = lastIndex(of: name, in: words, before: command, sentences: 1) else { return false }
        let introduced = words[max(0, at - 3)..<at].contains {
            !$0.pauses && ["a", "an", "the", "this", "my", "our", "your", "some", "these", "those", "old"].contains($0.key)
        }
        return !introduced
    }

    // MARK: Is it meant as a command?

    /// Words that lead into "delete that…" and make it part of what you're saying.
    private static let governors: Set<String> = [
        "to", "can", "could", "should", "would", "will", "may", "might", "must", "shall", "do", "does", "did", "don't", "didn't", "won't",
        "not", "never", "always", "i", "you", "we", "they", "he", "she", "it", "and", "or", "then", "let's", "lets", "just", "also", "help",
        "the", "a", "an", "of", "for", "with", "by", "if", "when", "that", "who", "which", "why", "how", "gonna", "wanna", "gotta", "go",
        "called", "named", "command", "phrase", "words", "word", "like", "so", "please", "try", "than", "as", "be", "is",
    ]
    private static let reporting: Set<String> = ["say", "says", "said", "saying", "tell", "tells", "told", "telling", "ask", "asks", "asked",
                                                 "type", "typed", "shout", "yell"]
    /// Words that carry the sentence on after "delete that last sentence", so it was a mention or an instruction to someone.
    private static let followers: Set<String> = [
        "from", "of", "in", "on", "at", "by", "for", "with", "before", "after", "when", "if", "because", "so", "and", "or", "but",
        "is", "was", "are", "were", "to", "as", "until", "unless", "while", "where", "which", "who", "command", "commands", "button",
        "feature", "key", "works", "worked", "work", "again", "instead", "than", "every", "into", "without",
    ]

    private static func isMeant(_ command: Command, in words: [SpokenWord], at i: Int) -> Bool {
        if i > 0 {
            let before = words[i - 1]
            if !before.pauses {
                if governors.contains(before.key) || before.key.hasSuffix("'ll") || before.key.hasSuffix("n't") { return false }
                // "tell him delete that last part"
                if (max(0, i - 2)..<i).contains(where: { reporting.contains(words[$0].key) && !words[$0].endsSentence }) { return false }
            } else if !before.endsSentence, reporting.contains(before.key) || ["then", "and", "so", "or", "first", "next"].contains(before.key) {
                // "When I say, delete that last sentence, …"
                return false
            }
        }
        guard command.end < words.count, !words[command.end - 1].pauses else { return true }
        let after = words[command.end].key
        if followers.contains(after) { return false }
        guard command.target == .that else { return true }
        // "delete that file": "that" points at the next word. "delete that the demo is at one": it can't.
        if command.verb == "scratch" { return !["idea", "plan", "itch", "thought", "one", "off"].contains(after) }
        return Clauses.startsClause(words, at: command.end) || SpokenWords.Kind.of(after) != nil
    }

    // MARK: Carrying it out

    /// Applies a command starting at `i`. Returns where to carry on, or nil if there's none.
    private static func run(_ words: inout [SpokenWord], at i: Int) -> Int? {
        guard let command = command(in: words, at: i), isMeant(command, in: words, at: i) else { return nil }
        switch command.target {
        case .that:
            if i > 0, !words[i - 1].endsSentence, let start = swapStart(in: words, before: i, newFrom: command.end) {
                words.removeSubrange(start..<command.end)
                return start
            }
            return dropSentences(1, &words, at: i, command.end)
        case .sentences(let n):
            return dropSentences(n, &words, at: i, command.end)
        case .paragraph:
            var start = max(0, i - 1)
            while start > 0, words[start - 1].breaks.isEmpty { start -= 1 }
            words.removeSubrange(start..<command.end)
            return start
        case .words(let n):
            return dropWords(n, &words, at: i, command.end)
        case .named(let name):
            guard let at = lastIndex(of: name, in: words, before: i, sentences: 3) else { return nil }
            return cut(at..<(at + name.count), from: &words, command: i..<command.end)
        case .partAbout(let name):
            guard let at = lastIndex(of: name, in: words, before: i, sentences: 5) else { return nil }
            return cut(part(around: at, in: words, before: i), from: &words, command: i..<command.end)
        }
    }

    private static func dropSentences(_ n: Int, _ words: inout [SpokenWord], at i: Int, _ end: Int) -> Int {
        var start = i
        for _ in 0..<n where start > 0 { start = Clauses.sentenceStart(words, before: start) }
        words.removeSubrange(start..<end)
        // The sentence before may have ended in just a comma.
        if start > 0, words[start - 1].trail == "," { words[start - 1].trail = "." }
        return start
    }

    private static func dropWords(_ n: Int, _ words: inout [SpokenWord], at i: Int, _ end: Int) -> Int {
        let start = max(0, i - n)
        let ending = i > 0 ? words[i - 1].trail : ""
        words.removeSubrange(start..<end)
        guard start > 0, !words[start - 1].endsSentence else { return start }
        if Fillers.neverLast.contains(words[start - 1].key) || dangling.contains(words[start - 1].key) {
            // "Let's meet at" waits for the next word.
            words[start - 1].trail = ""
            if start < words.count { SpokenWords.lowercaseIfOrdinary(&words[start]) }
        } else {
            words[start - 1].trail = ending
        }
        return start
    }

    /// Words left hanging when what followed them is taken out.
    static let dangling: Set<String> = ["and", "or", "but", "at", "on", "in", "by", "with", "to", "for", "of", "from", "the", "a", "an"]

    /// Takes words out of a sentence and closes the gap: "eggs, milk, and bread" without "bread" is "eggs and milk".
    private static func cut(_ range: Range<Int>, from words: inout [SpokenWord], command: Range<Int>) -> Int {
        let end = command.lowerBound
        var range = range
        var ending = words[range.upperBound - 1]
        let wasLast = ending.endsSentence || range.upperBound == end
        // Said in one breath with the command, the sentence ends where the command did.
        if !ending.endsSentence { ending = words[command.upperBound - 1] }
        words.removeSubrange(command)
        var removedAnd = false
        if wasLast {
            while range.lowerBound > 0, !words[range.lowerBound - 1].endsSentence, dangling.contains(words[range.lowerBound - 1].key) {
                removedAnd = removedAnd || words[range.lowerBound - 1].key == "and"
                range = (range.lowerBound - 1)..<range.upperBound
            }
        }
        words.removeSubrange(range)
        let at = range.lowerBound, removed = range.count
        if at > 0, wasLast, !words[at - 1].endsSentence {
            words[at - 1].trail = ending.trail
            words[at - 1].breaks = ending.breaks
            if removedAnd, let comma = closeList(&words, before: at) { return comma }
        }
        return max(0, end - removed)
    }

    /// "eggs, milk, and" lost its last item, so the comma before "milk" becomes the "and".
    /// Only for a list: one or two words after a comma, in a sentence that isn't "If it rains, …".
    /// Returns where the text carries on.
    private static func closeList(_ words: inout [SpokenWord], before end: Int) -> Int? {
        let sentence = Clauses.sentenceStart(words, before: end)
        guard let comma = (max(sentence, end - 3)..<max(sentence, end - 1)).last(where: { words[$0].trail == "," }),
              !Clauses.subordinators.contains(words[sentence].key) else { return nil }
        words[comma].trail = ""
        words.insert(SpokenWord(text: "and"), at: comma + 1)
        return end + 1
    }

    /// The part of the sentence holding `at`: from the comma or "and" before it to the next one.
    private static func part(around at: Int, in words: [SpokenWord], before limit: Int) -> Range<Int> {
        let joints: Set<String> = ["and", "but", "or", "because", "so", "with"]
        let sentence = Clauses.sentenceStart(words, before: at + 1)
        var start = at
        while start > sentence, !words[start - 1].pauses, !joints.contains(words[start].key) { start -= 1 }
        var end = at + 1
        while end < limit, !words[end - 1].pauses, !joints.contains(words[end].key) { end += 1 }
        return start..<end
    }

    private static func lastIndex(of name: [String], in words: [SpokenWord], before end: Int, sentences: Int) -> Int? {
        var start = end
        for _ in 0..<sentences where start > 0 { start = Clauses.sentenceStart(words, before: start) }
        guard end - name.count >= start else { return nil }
        return (start...(end - name.count)).last { SpokenWords.matches(name, in: words, at: $0) }
    }

    // MARK: Swaps

    /// "Let's meet Monday, scratch that, Tuesday": where the words that "Tuesday" replaces begin.
    /// The new words run from `newFrom` to the end of the sentence, five at most. They replace from the
    /// nearest earlier copy of their first two words, else of their first word, else as many words as
    /// they are (one or two). Nil when it's unclear; then the whole sentence goes.
    private static func swapStart(in words: [SpokenWord], before i: Int, newFrom: Int) -> Int? {
        guard newFrom < words.count else { return nil }
        let end = (words[newFrom...].firstIndex { $0.pauses } ?? words.count - 1) + 1
        guard end == words.count || words[end - 1].endsSentence else { return nil }
        let new = words[newFrom..<end].map(\.key)
        guard new.count <= 5 else { return nil }
        let sentence = Clauses.sentenceStart(words, before: i)
        return replacedStart(new, in: words, from: sentence, to: i, wholeThought: Clauses.startsClause(words, at: newFrom, before: end))
    }

    /// - Parameter wholeThought: the new words are a sentence of their own, so only a clear repeat counts.
    static func replacedStart(_ new: [String], in words: [SpokenWord], from: Int, to: Int, wholeThought: Bool = false,
                              twoWordsFirst: Bool = true, maxByCount: Int = 2) -> Int? {
        if twoWordsFirst, new.count >= 2, to - 2 >= from,
           let at = (from...(to - 2)).last(where: { words[$0].key == new[0] && words[$0 + 1].key == new[1] }) { return at }
        if wholeThought { return nil }
        if let at = (max(from, to - 6)..<to).last(where: { words[$0].key == new[0] }) { return at }
        return new.count <= maxByCount && to - from >= new.count ? to - new.count : nil
    }

    private static let swapCues = phrases("actually", "no", "wait", "sorry", "oops", "rather", "or rather", "i mean", "i meant", "make it",
                                          "make that", "scratch that", "delete that", "strike that", "never mind", "nevermind")
    private static let prepositions: Set<String> = ["by", "on", "at", "in", "for"]
    /// "Monday, actually Tuesday works better" is a new thought, not a swap.
    private static let verbsAfterSwap: Set<String> = ["is", "was", "are", "were", "works", "work", "worked", "would", "will", "sounds", "might",
                                                      "could", "can", "seems", "looks", "isn't", "wasn't", "of", "more"]

    /// "Monday, actually Tuesday" → "Tuesday": both are the same kind of word (a day, a month,
    /// a number), so the swap is certain. Anything less clear is left for Smart Cleanup.
    private static func swapLikeForLike(_ words: inout [SpokenWord], at i: Int) -> Int? {
        guard let kind = SpokenWords.Kind.of(words[i].key), !words[i].trail.contains("?"), words[i].breaks.isEmpty else { return nil }
        let halves: Set<String> = ["am", "pm", "a.m", "p.m", "o'clock"]
        var oldEnd = i + 1
        if kind == .number, !words[i].pauses, oldEnd < words.count, halves.contains(words[oldEnd].key) { oldEnd += 1 }
        let newSentence = words[oldEnd - 1].endsSentence
        var j = oldEnd
        while let n = SpokenWords.longest(swapCues, in: words, at: j) { j += n }
        guard j > oldEnd, j < words.count, !words[j - 1].endsSentence || words[j - 1].key == "that" else { return nil }

        var new = j
        let hasPreposition = prepositions.contains(words[j].key) && !words[j].pauses && j + 1 < words.count
        if hasPreposition { new += 1 }
        guard SpokenWords.Kind.of(words[new].key) == kind else { return nil }
        // "twenty five, actually twenty six" needs more than one word swapped.
        if kind == .number {
            if i > 0, SpokenWords.numberWords.contains(words[i - 1].key) { return nil }
            if new + 1 < words.count, !words[new].pauses, SpokenWords.Kind.of(words[new + 1].key) == .number { return nil }
        }
        if new + 1 < words.count, !words[new].pauses {
            if verbsAfterSwap.contains(words[new + 1].key) { return nil }
            // After a full stop, only a fragment ("Actually, Tuesday.") is a swap.
            if newSentence, !halves.contains(words[new + 1].key), !prepositions.contains(words[new + 1].key) { return nil }
        }
        // Keep "PM" when only the number changed: "3 PM, actually 4" → "4 PM".
        if oldEnd > i + 1, new + 1 >= words.count || !halves.contains(words[new + 1].key) {
            words[i].text = words[new].text
            words[oldEnd - 1].trail = words[new].trail
            words[oldEnd - 1].breaks = words[new].breaks
            words.removeSubrange(oldEnd...new)
            return i
        }
        var start = i
        if hasPreposition, i > 0, prepositions.contains(words[i - 1].key) { start = i - 1 }
        SpokenWords.lowercaseIfOrdinary(&words[hasPreposition ? j : new])
        words.removeSubrange(start..<(hasPreposition ? j : new))
        // Look again from here: "Monday, no Tuesday, no Wednesday".
        return start
    }
}
