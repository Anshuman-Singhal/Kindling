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
        /// "delete that part about the notebook".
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
    /// These take back what you just said on their own. The other verbs are just as often an instruction
    /// ("undo that last part", "remove the last word"), so they only count with "last sentence".
    private static let coreVerbs: Set<String> = ["delete", "scratch", "strike", "erase"]
    private static let verbs = phrases("delete", "scratch", "strike", "erase", "remove", "undo", "cut", "take out", "get rid of", "cross out")
    private static let tails = phrases("please", "i said", "i just said", "that i said", "that i just said")
    private static let counts = ["one": 1, "two": 2, "couple": 2, "three": 3, "few": 3, "four": 4, "five": 5,
                                 "2": 2, "3": 3, "4": 4, "5": 5]

    /// Reads a command that starts exactly at `i` (lead-ins included). Only its wording, not yet whether it was meant.
    private static func command(in words: [SpokenWord], at i: Int) -> Command? {
        var j = i
        // "Uh, delete that last sentence" is often heard as "I delete that last sentence."
        let heardI = words[i].key == "i" && !words[i].pauses && i > 0 && words[i - 1].pauses
        if heardI { j += 1 }
        while let n = SpokenWords.longest(leadIns, in: words, at: j) { j += n }
        // "take that last sentence out"
        if SpokenWords.matches(["take"], in: words, at: j), !words[j].pauses,
           let object = object(in: words, at: j + 1, verb: "take", commandStart: i), !words[object.end - 1].pauses,
           object.end < words.count, ["out", "back"].contains(words[object.end].key) {
            return withTail(Command(end: object.end + 1, target: object.target, verb: "take"), words)
        }
        guard let n = SpokenWords.longest(verbs, in: words, at: j) else { return nil }
        let verb = words[j].key
        // The speech model sometimes hears "scratch. That".
        if words[j + n - 1].pauses, verb != "scratch" { return nil }
        guard let found = object(in: words, at: j + n, verb: verb, commandStart: i).map({ withTail($0, words) }) else { return nil }
        if heardI {
            guard case .sentences = found.target, found.end == words.count || words[found.end - 1].pauses else { return nil }
        }
        return found
    }

    private static func withTail(_ command: Command, _ words: [SpokenWord]) -> Command {
        guard !words[command.end - 1].pauses, let n = SpokenWords.longest(tails, in: words, at: command.end) else { return command }
        var c = command
        c.end += n
        return c
    }

    /// Walks the words of a command, stopping at the first pause.
    private struct Reader {
        let words: [SpokenWord]
        var i: Int
        private let start: Int

        init(_ words: [SpokenWord], at i: Int) {
            self.words = words
            self.i = i
            start = i
        }

        /// The next word, if it was said in the same breath.
        var next: String? { i < words.count && (i == start || !words[i - 1].pauses) ? words[i].key : nil }

        /// Steps over the next word if it's one of these.
        mutating func take(_ options: Set<String>) -> String? {
            guard let word = next, options.contains(word) else { return nil }
            i += 1
            return word
        }
    }

    /// What to take back, read from `start`. `commandStart` is where the whole command began, so
    /// words it names are looked up before it.
    private static func object(in words: [SpokenWord], at start: Int, verb: String, commandStart: Int) -> Command? {
        var reader = Reader(words, at: start)
        let determiner = reader.take(["that", "the", "this", "my", "those", "these"])
        return unit(reader, determiner: determiner, verb: verb)
            ?? named(reader, determiner: determiner, verb: verb, commandStart: commandStart)
    }

    /// "[that] [whole] [last] [two] sentence(s)", "[that] last word".
    private static func unit(_ reader: Reader, determiner: String?, verb: String) -> Command? {
        var reader = reader
        _ = reader.take(["whole", "entire", "very"])
        let last = reader.take(["last", "previous", "final"]) != nil
        let count = reader.take(Set(counts.keys)).flatMap { counts[$0] } ?? 1
        if count == 2 { _ = reader.take(["of"]) }
        guard let unit = reader.next else { return nil }
        reader.i += 1
        // "that part about the budget" names its words.
        if reader.next == "about" { return nil }

        let that = ["that", "this", "those"].contains(determiner)
        let target: Target
        switch unit {
        case "sentence", "sentences":
            guard that || (last && (determiner == nil || coreVerbs.contains(verb))) else { return nil }
            target = .sentences(count)
        case "part", "parts", "bit", "phrase":
            guard that || last, coreVerbs.contains(verb) else { return nil }
            target = .sentences(count)
        case "word", "words":
            guard that || last, coreVerbs.contains(verb) else { return nil }
            target = .words(count)
        case "line", "lines", "thing", "paragraph":
            // "delete that line" or "delete the last line" is as likely about a file, so these need "that last".
            guard that, last, coreVerbs.contains(verb) else { return nil }
            target = unit == "paragraph" ? .paragraph : .sentences(count)
        default:
            return nil
        }
        return Command(end: reader.i, target: target, verb: verb)
    }

    /// "the word really", "that part about the budget", "that budget part", "that bread", or just "that".
    private static func named(_ reader: Reader, determiner: String?, verb: String, commandStart: Int) -> Command? {
        guard let determiner, ["the", "that"].contains(determiner), coreVerbs.contains(verb) else { return nil }
        let words = reader.words, first = reader.i
        if let w = reader.next, ["word", "words", "phrase"].contains(w), !quotesText(words, before: commandStart),
           let name = name(in: words, from: first + 1) {
            return Command(end: first + 1 + name.count, target: .named(name), verb: verb)
        }
        guard determiner == "that" else { return nil }
        if SpokenWords.matches(["part", "about"], in: words, at: first) || SpokenWords.matches(["bit", "about"], in: words, at: first),
           let name = name(in: words, from: first + 2) {
            // "the umbrella" also finds "the blue umbrella".
            let bare = name.count > 1 && Clauses.determiners.contains(name[0]) ? Array(name.dropFirst()) : name
            return Command(end: first + 2 + name.count, target: .partAbout(bare), verb: verb)
        }
        if reader.next != nil, let name = name(in: words, from: first) {
            if name.count > 1, ["part", "bit"].contains(name[name.count - 1]) {
                return Command(end: first + name.count, target: .partAbout(name.dropLast()), verb: verb)
            }
            if isEcho(name, in: words, before: commandStart) {
                return Command(end: first + name.count, target: .named(name), verb: verb)
            }
        }
        return Command(end: first, target: .that, verb: verb)
    }

    /// The words from `i` to the next pause, up to four of them.
    private static func name(in words: [SpokenWord], from i: Int) -> [String]? {
        guard i < words.count, i == 0 || !words[i - 1].pauses else { return nil }
        let end = (words[i...].firstIndex { $0.pauses } ?? words.count - 1) + 1
        return end - i <= 4 ? words[i..<end].map(\.key) : nil
    }

    /// "The title says hello world. Delete the word hello" is about the title, not your words.
    private static func quotesText(_ words: [SpokenWord], before i: Int) -> Bool {
        words[Clauses.sentenceStart(words, before: i)..<i].contains {
            ["says", "say", "said", "reads", "called", "titled", "named", "labeled", "spells"].contains($0.key)
        }
    }

    /// "Eggs, milk and bread. Delete that bread" repeats words you just said, so they go. "The repo has
    /// old code. Delete that code" is about the code itself. The difference: the words were the last
    /// thing said, and were an item in a list, a day, a time or a number, or part of a phrase like "at noon".
    private static func isEcho(_ name: [String], in words: [SpokenWord], before command: Int) -> Bool {
        let at = command - name.count
        guard at > 0, SpokenWords.matches(name, in: words, at: at) else { return false }
        return words[at - 1].trail == "," || !words[at - 1].breaks.isEmpty || ["and", "or"].contains(words[at - 1].key) || prepositions.contains(words[at - 1].key)
            || prepositions.contains(name[0]) || name[0] == "with" || SpokenWords.Kind.of(name[name.count - 1]) != nil
    }

    // MARK: Is it meant as a command?

    /// Words that lead into "delete that…" and make it part of what you're saying.
    private static let governors: Set<String> = [
        "to", "can", "could", "should", "would", "will", "may", "might", "must", "shall", "do", "does", "did", "don't", "didn't",
        "won't", "not", "never", "always", "from", "fix", "test", "use", "i", "you", "we", "they", "he", "she", "it", "and", "or", "but",
        "then", "let's", "lets", "just", "also", "help", "the", "a", "an", "of", "for", "with", "by", "if", "when", "that", "who",
        "which", "why", "how", "gonna", "wanna", "gotta", "go", "called", "named", "command", "phrase", "words", "word", "like",
        "so", "please", "try", "than", "as", "be", "is",
    ]
    private static let reporting: Set<String> = ["say", "says", "said", "saying", "tell", "tells", "told", "telling", "ask", "asks", "asked",
                                                 "type", "typed", "shout", "yell"]
    /// Words that carry the sentence on after "delete that last sentence", so it was a mention or an instruction to someone.
    private static let followers: Set<String> = [
        "from", "of", "in", "on", "at", "by", "for", "with", "before", "after", "when", "if", "because", "so", "and", "or", "but",
        "is", "was", "are", "were", "to", "as", "until", "unless", "while", "where", "which", "who", "command", "commands",
        "button", "feature", "key", "never", "always", "only", "doesn't", "isn't", "won't", "should", "needs", "would", "can",
        "will", "has", "does", "works", "worked", "work", "again", "instead", "than", "every", "into", "without",
    ]

    private static func isMeant(_ command: Command, in words: [SpokenWord], at i: Int) -> Bool {
        // Nothing said yet: "Remove that last sentence" is about text somewhere else.
        if i == 0, !coreVerbs.contains(command.verb) { return false }
        if i > 0 {
            let before = words[i - 1]
            if !before.pauses {
                if governors.contains(before.key) || before.key.hasSuffix("'ll") || before.key.hasSuffix("n't") { return false }
                // "tell him delete that last part"
                if (max(0, i - 2)..<i).contains(where: { reporting.contains(words[$0].key) && !words[$0].endsSentence }) { return false }
            }
            // "When I say, delete that last sentence, …", "Then, delete that last sentence".
            if before.pauses, !before.endsSentence,
               reporting.contains(before.key) || ["then", "and", "but", "so", "or", "first", "next"].contains(before.key) { return false }
            // "On the homepage, delete that last sentence" says where, so it's an instruction.
            let sentence = Clauses.sentenceStart(words, before: i)
            if !before.endsSentence, prepositions.contains(words[sentence].key),
               !(sentence..<i).contains(where: { Clauses.startsClause(words, at: $0, before: i) }) { return false }
        }
        guard command.end < words.count else { return true }
        let after = words[command.end].key
        if words[command.end - 1].pauses {
            // "Go to the intro, delete that last sentence, and save": one instruction after another.
            return !(words[command.end - 1].trail == "," && after == "and" && !Clauses.startsClause(words, at: command.end + 1))
        }
        if followers.contains(after) { return false }
        guard command.target == .that else { return true }
        // "delete that file": "that" points at the next word. "delete that the demo is at one": it can't.
        return Clauses.subjectPronouns.contains(after) || Clauses.determiners.contains(after) || SpokenWords.Kind.of(after) != nil
            || ["let's", "thanks", "thank", "please", "hey", "actually", "send", "tell", "bring", "make", "let", "ask", "meet", "get", "take",
                "give", "keep", "add", "go", "buy", "put", "try", "find", "use"].contains(after) || after.contains("'")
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
            return i > 0 ? dropWords(n, &words, at: i, command.end) : nil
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
        guard start > 0 else { return start }
        // The sentence before may have ended in just a comma.
        if words[start - 1].trail == "," { words[start - 1].trail = "." }
        // A line break that led into the removed sentence goes too, if nothing follows.
        if start == words.count { words[start - 1].breaks = "" }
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
        if !wasLast, words[end - 1].trail == "," { words[end - 1].trail = ending.trail }
        var removedAnd = false
        if wasLast {
            while range.lowerBound > 0, !words[range.lowerBound - 1].endsSentence, dangling.contains(words[range.lowerBound - 1].key) {
                removedAnd = removedAnd || words[range.lowerBound - 1].key == "and"
                range = (range.lowerBound - 1)..<range.upperBound
            }
        }
        // "Sam is late, and we ship" without its first part doesn't open on "and".
        if range.lowerBound == 0 || words[range.lowerBound - 1].endsSentence, range.upperBound < words.count,
           !words[range.upperBound - 1].endsSentence, ["and", "but", "or"].contains(words[range.upperBound].key) {
            range = range.lowerBound..<(range.upperBound + 1)
        }
        words.removeSubrange(range)
        if range.lowerBound == words.count, range.lowerBound > 0 { words[range.lowerBound - 1].breaks = "" }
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

    private static let clearCues = phrases("actually", "no wait", "wait no", "or rather", "i mean", "i meant", "make that", "actually make it",
                                           "scratch that", "delete that", "strike that", "never mind", "nevermind")
    /// These open other sentences too ("at five, no one answered"), so the new word must stand on its own.
    private static let looseCues = phrases("no", "wait", "sorry", "oops")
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
        var clear = false
        while true {
            if let n = SpokenWords.longest(clearCues, in: words, at: j) { j += n; clear = true; continue }
            guard let n = SpokenWords.longest(looseCues, in: words, at: j) else { break }
            j += n
        }
        // "No wait, make it Tuesday". Alone, "make it 20 on mobile" is an instruction.
        if j > oldEnd, SpokenWords.matches(["make", "it"], in: words, at: j) { j += 2; clear = true }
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
        if !clear, words[new].key == "one" { return nil }
        if new + 1 < words.count, !words[new].pauses {
            if !clear, !halves.contains(words[new + 1].key), !prepositions.contains(words[new + 1].key),
               words[new + 1].key != "and" { return nil }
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
