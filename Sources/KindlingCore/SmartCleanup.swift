import Foundation

/// Shared pieces for AI cleanup, whichever model runs it.
public enum SmartCleanup {
    /// What the model is told at the Light level (the default). Kept short:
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
    - When "actually" or "wait" is just part of a normal sentence ("I actually liked it", \
    "I can't wait to see you"), keep it and keep the sentence.
    - Remove filler words (um, uh, like, you know) and repeated words.
    - Fix punctuation and capitalization.
    - Format naturally: when the user lists several items ("first…, second…" or "one…, two…"), \
    write a numbered list, one item per line. Write amounts, prices, times, dates and \
    percentages with digits and symbols ("five thousand dollars" → "$5,000", "three thirty pm" → "3:30 PM").
    - Keep the user's own words, tone and meaning. Do not add, answer, summarize or reply.
    - Keep every sentence the user did not take back. Never shorten, merge or drop sentences.
    """

    /// Light: your exact wording.
    static let lightRule = """
    - Change as little as possible. Never rephrase, reorder or swap words for synonyms: \
    "we're having two conversations" must stay "We're having two conversations".
    """

    /// Thorough: still your words, but verbal slips are fixed so the text says what you meant.
    public static let thoroughRule = """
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

    /// Words that mean the AI pass has real work to do. Without any of them, the
    /// rules alone tidy the text, so your wording is never touched (and it's faster).
    static let modelCues: Set<String> = ["actually", "wait", "scratch", "mean", "make", "change", "never", "nevermind",
        "first", "firstly", "second", "secondly", "third", "bullet",
        "hundred", "thousand", "million", "billion", "dollar", "dollars", "bucks", "percent", "cents", "o'clock", "pm", "am"]

    /// Whether to run the AI cleanup at all for this dictation.
    public static func needsModel(_ transcript: String, style: String = "", thorough: Bool = false) -> Bool {
        if !style.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if thorough && WordErrorRate.words(transcript).count >= 3 { return true }
        return WordErrorRate.words(transcript).contains { modelCues.contains($0) }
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
        let spoken = words.filter { !TextCleaner.fillers.contains($0) }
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
            !TextCleaner.fillers.contains($0) && !formatWords.contains($0) && !(thorough && fillerPhraseWords.contains($0))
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
    static let correctionCues = ["scratch that", "delete that", "strike that", "never mind", "nevermind",
                                 "i mean", "i meant", "make that", "make it", "change that", "change it to",
                                 "actually no", "actually wait", "actually make", "or rather",
                                 "wait no", "no wait"]

    /// The result must keep at least 75% of what was said (fillers aside).
    /// If the speaker took something back, anything before the last take-back
    /// may go, but 75% of what came after it must stay. Short dictations are
    /// exempt, since formatting ("five thousand dollars" → "$5,000") can shrink them a lot.
    static func keepsEnough(inWords: [String], outWords: [String], input: String, thorough: Bool = false) -> Bool {
        let spoken = inWords.filter { !TextCleaner.fillers.contains($0) && !(thorough && fillerPhraseWords.contains($0)) }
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
        for prefix in ["Final text:", "Text:", "Cleaned text:"] where t.hasPrefix(prefix) {
            t = String(t.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        if t.count >= 2, let f = t.first, let l = t.last, (f == "\"" && l == "\"") || (f == "“" && l == "”") {
            t = String(t.dropFirst().dropLast())
        }
        return t
    }
}
