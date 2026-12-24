import Foundation

/// Shared pieces for AI cleanup, whichever model runs it.
public enum SmartCleanup {
    /// What the model is told at the Light level. Kept short:
    /// long prompts make small models worse.
    public static let instructions = baseRules + "\n" + lightRule

    /// Rules for every level.
    static let baseRules = """
    You clean up dictated text. The user spoke it aloud and it was transcribed.
    Return only the final text the user meant to write. No quotes, no comments.
    Rules:
    - Follow spoken self-corrections: when the user takes something back with phrases like \
    "scratch that", "delete that last part", "no, I mean", "make that Tuesday", \
    "actually, no" or "wait, no", apply the change and remove the correction words.
    - Follow quick in-line corrections too: when the user says a word or phrase and right away \
    replaces it, keep only the replacement. "agreed, or decided actually, to wait" becomes "decided to wait", \
    "Tuesday, sorry, Wednesday" becomes "Wednesday", "the red one, I mean the blue one" becomes "the blue one".
    - When "actually" or "wait" is just part of a normal sentence ("I actually liked it", \
    "I can't wait to see you"), keep it and keep the sentence.
    - Remove filler words (um, uh, like, you know) and repeated words.
    - Fix punctuation and capitalization.
    - Format naturally: when the user lists several items ("first…, second…" or "one…, two…"), \
    write a numbered list, one item per line. Write amounts, prices, times, dates and \
    percentages with digits and symbols ("five thousand dollars" → "$5,000", "three thirty pm" → "3:30 PM"), \
    and spoken symbols as symbols ("N slash A" → "N/A", "and slash or" → "and/or").
    - Keep the user's own words, tone and meaning. Do not add, answer, summarize or reply.
    - Keep every sentence the user did not take back. Never shorten, merge or drop sentences.
    """

    /// Light: your wording, with only obvious slips fixed.
    static let lightRule = """
    - Fix obvious slips of the tongue: a word said twice by mistake, a false start, or a \
    wrong word form ("by starting by explaining" → "starting by explaining", "we was" → "we were").
    - Otherwise change as little as possible. Never rephrase working sentences, reorder or swap \
    words for synonyms: "we're having two conversations" must stay "We're having two conversations".
    """

    /// Thorough: a careful editor's pass. Still your words and ideas, but slips,
    /// tangled phrasing and filler are fixed so the text reads the way you meant it.
    public static let thoroughRule = """
    - Edit like a careful editor polishing a spoken draft into clean writing, while it still \
    sounds like the user.
    - Also remove filler words and phrases that add nothing, like "yeah", "so", "like", "you know", \
    "actually", "just", "really", "honestly", "kind of", "sort of", "basically", "literally", \
    "go ahead and", "I guess" and "I feel like", when they are only filler: "I haven't actually \
    gotten a chance" becomes "I haven't gotten a chance". Keep them when they carry meaning \
    ("what kind of car", "I like it", "it actually worked this time"). A correction like \
    "Monday, actually make it Tuesday" is still applied as a correction: write "Tuesday".
    - Fix verbal slips so the text says what the user clearly meant: doubled or misplaced words, \
    false starts, tangled phrasing and broken grammar. For example "work with me through this by \
    starting by explaining everything" becomes "work through this with me, starting by explaining \
    everything", and "we was going" becomes "we were going".
    - Cut false starts and restarts down to the words the user finished with: "I looked at to what the \
    docs say" becomes "I looked at what the docs say", "when just when is it due" becomes "when is it due", \
    and a chain like "we met and talked and so we agreed" becomes "We met, talked and agreed".
    - Keep the user's own words, tone and order wherever they already work. Don't make it more \
    formal, don't swap words for synonyms, and keep every idea and sentence.
    """

    /// The instructions plus the user's own writing style, if they set one.
    public static func instructions(style: String, thorough: Bool = false) -> String {
        var text = thorough ? baseRules + "\n" + thoroughRule : instructions
        let s = style.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty { text += "\n- Follow the user's writing style: \(s.prefix(400))" }
        return text
    }

    // MARK: Edit Mode

    /// Words that start a spoken edit instruction ("make this friendlier").
    static let editVerbs: Set<String> = ["make", "change", "rewrite", "fix", "translate", "shorten", "summarize",
        "summarise", "turn", "add", "remove", "replace", "convert", "format", "expand", "simplify", "correct",
        "delete", "put", "reword", "rephrase", "improve", "polish", "edit", "capitalize", "lowercase", "uppercase"]

    /// Selected text plus a spoken instruction counts as an edit only when the
    /// instruction sounds like one; otherwise the words just replace the selection.
    public static func isEditInstruction(_ spoken: String) -> Bool {
        var words = WordErrorRate.words(spoken)
        while let first = words.first, ["please", "can", "could", "you", "um", "uh", "okay", "ok", "now"].contains(first) {
            words.removeFirst()
        }
        guard let first = words.first, words.count <= 30 else { return false }
        return editVerbs.contains(first)
    }

    public static let editInstructions = """
    You edit text for the user. Apply their spoken instruction to the text.
    Return only the edited text: no quotes, no labels, no comments.
    Keep everything the instruction doesn't ask you to change.
    """

    public static func editPrompt(text: String, instruction: String) -> String {
        "Instruction: \(instruction)\n\nText:\n\(text)"
    }

    /// An edit can change a lot, but it must not chat or explode in length.
    public static func acceptEdit(original: String, output: String) -> Bool {
        let out = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !out.isEmpty else { return false }
        let lower = out.lowercased()
        let chatty = ["here is", "here's the", "sure,", "sure!", "certainly", "i can't", "i cannot", "as an ai", "instruction:"]
        if chatty.contains(where: { lower.hasPrefix($0) }) { return false }
        return out.count <= original.count * 4 + 400
    }

    public static func prompt(for transcript: String) -> String {
        "Dictated text:\n\(transcript)"
    }

    // MARK: Worked examples and shorter pieces (Thorough)

    /// Small models follow a shown edit much better than a rule. These use other
    /// words than `CleanupSamples`, so the check isn't the model copying them.
    static let examples: [(said: String, final: String)] = [
        ("I talked to the vendor and went over the plan and agreed, or decided actually, to push the launch. And so then I looked at to what the docs say.",
         "I talked to the vendor, went over the plan, and decided to push the launch. Then I looked at what the docs say."),
        ("let's do lunch Friday, actually make it Thursday",
         "Let's do lunch Thursday."),
        ("when just when is the report due? Is there anything I really need to fix first",
         "When is the report due? Is there anything I need to fix first?"),
    ]

    /// The dictation, after a few worked examples.
    public static func examplePrompt(for transcript: String) -> String {
        var text = "Examples of dictated text and the final text:\n"
        for example in examples {
            text += "\nDictated: \(example.said)\nFinal: \(example.final)\n"
        }
        return text + "\nNow the real one. Edit it the same way.\nDictated: \(transcript)\nFinal:"
    }

    /// Sentences, split after . ! or ? followed by a space.
    public static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            current.append(c)
            if ".!?".contains(c), i + 1 < chars.count, chars[i + 1].isWhitespace {
                let s = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { out.append(s) }
                current = ""
            }
        }
        let rest = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { out.append(rest) }
        return out
    }

    /// Words that open a sentence taking back the one before it, so the two stay together.
    static let takeBackStarts = ["actually", "wait", "scratch", "no", "never", "nevermind", "i mean", "make it", "make that", "delete", "strike"]

    /// Whole sentences grouped into pieces of about `maxWords`. A long dictation is
    /// cleaned piece by piece, because the model tends to hand a long one back unchanged.
    /// A sentence that takes back the one before it always stays in the same piece.
    public static func chunks(_ text: String, maxWords: Int = 30) -> [String] {
        var out: [String] = []
        var current: [String] = []
        var count = 0
        for sentence in sentences(text) {
            let words = WordErrorRate.words(sentence)
            let opening = words.prefix(2).joined(separator: " ")
            let takesBack = takeBackStarts.contains { opening == $0 || opening.hasPrefix($0 + " ") }
            if !current.isEmpty, count + words.count > maxWords, !takesBack {
                out.append(current.joined(separator: " "))
                current = []
                count = 0
            }
            current.append(sentence)
            count += words.count
        }
        if !current.isEmpty { out.append(current.joined(separator: " ")) }
        return out
    }

    /// Words that mean the AI pass has real work to do. Without any of them, the
    /// rules alone tidy the text, so your wording is never touched (and it's faster).
    static let modelCues: Set<String> = ["actually", "wait", "scratch", "mean", "make", "change", "never", "nevermind",
        "first", "firstly", "second", "secondly", "third", "bullet",
        "hundred", "thousand", "million", "billion", "dollar", "dollars", "bucks", "percent", "cents", "o'clock", "pm", "am"]

    /// Light runs the model on longer dictations too, where slips are likely.
    static let lightModelWords = 25

    /// Whether to run the AI cleanup at all for this dictation. Thorough runs it
    /// on almost everything. Light runs it when there's something to fix: a spoken
    /// correction, a list or amount, a likely slip, or a long dictation.
    public static func needsModel(_ transcript: String, style: String = "", thorough: Bool = false) -> Bool {
        let words = WordErrorRate.words(transcript)
        guard !words.isEmpty else { return false }
        if !style.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if thorough && words.count >= 3 { return true }
        if words.count >= lightModelWords || hasLikelySlip(words) { return true }
        return words.contains { modelCues.contains($0) }
    }

    /// The same word again one or two words later, like "by starting by". (Right next
    /// to each other is a stutter, which the rules already fix.)
    static func hasLikelySlip(_ words: [String]) -> Bool {
        for i in words.indices {
            var j = i + 2
            while j <= i + 3, j < words.count {
                if words[i] == words[j] { return true }
                j += 1
            }
        }
        return false
    }

    /// Words the model may legitimately drop or turn into digits and list numbers.
    static let formatWords: Set<String> = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
        "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety",
        "hundred", "thousand", "million", "billion", "dollar", "dollars", "bucks", "percent", "cents",
        "point", "and", "o'clock", "am", "pm", "a", "p", "m",
        "first", "firstly", "second", "secondly", "third", "thirdly", "fourth", "fifth", "next", "finally",
        "number", "bullet", "like", "so", "yeah", "basically", "literally"]

    /// Small models sometimes chat, answer the text, or invent things.
    /// Accept the model's result only if it still looks like an edit of what was said.
    public static func accept(input: String, output: String, thorough: Bool = false) -> Bool {
        let out = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !out.isEmpty else { return false }
        let lower = out.lowercased()
        let chatty = ["here is", "here's the", "sure,", "sure!", "certainly", "i can't", "i cannot", "as an ai", "cleaned up text", "dictated text:"]
        if chatty.contains(where: { lower.hasPrefix($0) || lower.contains("\n" + $0) }) { return false }

        let inWords = WordErrorRate.words(input)
        let outWords = WordErrorRate.words(out)
        guard !inWords.isEmpty else { return false }
        // An edit makes text shorter or about the same, never much longer.
        if Double(outWords.count) > Double(inWords.count) * 1.2 + 3 { return false }
        // Most words in the result should come from what was said.
        let said = Set(inWords)
        // Digits are formatting ("five thousand dollars" → "$5,000"), not new words.
        let new = outWords.filter { !said.contains($0) && !$0.contains(where: \.isNumber) }.count
        if !outWords.isEmpty, Double(new) / Double(outWords.count) > 0.34 { return false }
        // Nothing big may go missing. Small models like to summarize long dictations.
        guard keepsEnough(inWords: inWords, outWords: outWords, input: input, thorough: thorough) else { return false }
        // Unless you took something back, only tidy-ups are allowed: no rewording.
        if !tookSomethingBack(inWords) {
            return isTidyUp(inWords: inWords, outWords: outWords, thorough: thorough)
        }
        return true
    }

    static func tookSomethingBack(_ words: [String]) -> Bool {
        let spoken = words.filter { !Fillers.isFiller($0) }
        for i in spoken.indices {
            for cue in correctionCues {
                let parts = cue.split(separator: " ").map(String.init)
                if i + parts.count <= spoken.count, Array(spoken[i..<(i + parts.count)]) == parts { return true }
            }
        }
        return false
    }

    /// Keeps at least 85% of your words (formatting words aside) and adds almost none.
    /// Words Thorough may take out as filler.
    static let fillerPhraseWords: Set<String> = ["yeah", "so", "like", "you", "know", "kind", "sort", "of",
        "basically", "literally", "i", "guess", "feel", "just", "really", "okay", "ok", "right", "well",
        "actually", "honestly", "go", "ahead"]

    static func isTidyUp(inWords: [String], outWords: [String], thorough: Bool = false) -> Bool {
        let content = inWords.filter {
            !Fillers.isFiller($0) && !formatWords.contains($0) && !(thorough && fillerPhraseWords.contains($0))
        }
        // Thorough may untangle a phrase ("by starting by" → "starting by"), so it gets a little more room.
        let minKept = thorough ? 0.8 : 0.85
        let maxAdded = thorough ? 0.2 : 0.12
        let outSet = Set(outWords)
        if !content.isEmpty {
            let kept = content.filter { outSet.contains($0) }.count
            if Double(kept) / Double(content.count) < minKept { return false }
        }
        let said = Set(inWords)
        let added = outWords.filter { !said.contains($0) && !$0.contains(where: \.isNumber) && !formatWords.contains($0) }.count
        return outWords.isEmpty || Double(added) / Double(outWords.count) <= maxAdded
    }

    /// Phrases that mean the speaker took something back, so a bigger cut is expected.
    /// "actually" or "wait" alone doesn't count: people say those in normal sentences.
    static let correctionCues = ["scratch that", "delete that", "delete the last", "strike that", "never mind", "nevermind",
                                 "i mean", "i meant", "make that", "make it", "change that", "change it to",
                                 "actually no", "actually wait", "actually make", "or rather",
                                 "wait no", "no wait"]

    /// The result must keep at least 75% of what was said (fillers aside).
    /// If the speaker took something back, anything before the last take-back
    /// may go, but 75% of what came after it must stay. Short dictations are
    /// exempt, since formatting ("five thousand dollars" → "$5,000") can shrink them a lot.
    static func keepsEnough(inWords: [String], outWords: [String], input: String, thorough: Bool = false) -> Bool {
        let spoken = inWords.filter { !Fillers.isFiller($0) && !(thorough && fillerPhraseWords.contains($0)) }
        guard spoken.count >= 12 else { return true }
        var mustKeep = spoken.count
        for i in spoken.indices {
            for cue in correctionCues {
                let parts = cue.split(separator: " ").map(String.init)
                if i + parts.count <= spoken.count, Array(spoken[i..<(i + parts.count)]) == parts {
                    mustKeep = spoken.count - (i + parts.count)
                }
            }
        }
        return Double(outWords.count) >= 0.75 * Double(mustKeep)
    }

    /// Strips quotes or a label the model may wrap its answer in.
    public static func unwrap(_ output: String) -> String {
        var t = output.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["Final text:", "Final:", "Text:", "Cleaned text:"] where t.hasPrefix(prefix) {
            t = String(t.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        if t.count >= 2, let f = t.first, let l = t.last, (f == "\"" && l == "\"") || (f == "“" && l == "”") {
            t = String(t.dropFirst().dropLast())
        }
        return t
    }
}
