import Foundation

/// Shared pieces for AI cleanup, whichever model runs it.
public enum SmartCleanup {
    /// What the model is told. Kept short: long prompts make small models worse.
    public static let instructions = """
    You clean up dictated text. The user spoke it aloud and it was transcribed.
    Return only the final text the user meant to write. No quotes, no comments.
    Rules:
    - Follow spoken self-corrections. If the user says things like "actually", "wait", \
    "no, I mean", "scratch that", "delete that last part", or "change X to Y", apply the \
    change and remove the correction words.
    - Remove filler words (um, uh, like, you know) and repeated words.
    - Fix punctuation and capitalization.
    - Format naturally: when the user lists several items ("first…, second…" or "one…, two…"), \
    write a numbered list, one item per line. Write amounts, prices, times, dates and \
    percentages with digits and symbols ("five thousand dollars" → "$5,000", "three thirty pm" → "3:30 PM").
    - Keep the user's own words, tone and meaning. Do not add, answer, summarize or reply.
    - Keep every sentence the user did not take back. Never shorten, merge or drop sentences.
    """

    /// The instructions plus the user's own writing style, if they set one.
    public static func instructions(style: String) -> String {
        let s = style.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return instructions }
        return instructions + "\n- Follow the user's writing style: \(s.prefix(400))"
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

    /// Small models sometimes chat, answer the text, or invent things.
    /// Accept the model's result only if it still looks like an edit of what was said.
    public static func accept(input: String, output: String) -> Bool {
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
        let new = outWords.filter { !said.contains($0) }.count
        if !outWords.isEmpty, Double(new) / Double(outWords.count) > 0.34 { return false }
        // Nothing big may go missing. Small models like to summarize long dictations.
        return keepsEnough(inWords: inWords, outWords: outWords, input: input)
    }

    /// Phrases that mean the speaker took something back, so a bigger cut is expected.
    static let correctionCues = ["actually", "wait", "scratch that", "delete that", "strike that",
                                 "i mean", "make that", "change that", "never mind", "nevermind"]

    /// The result must keep most of what was said (fillers aside): 75% of the
    /// words normally, 45% when the speaker corrected themselves. Short
    /// dictations are exempt, since formatting ("five thousand dollars" → "$5,000")
    /// can shrink them a lot.
    static func keepsEnough(inWords: [String], outWords: [String], input: String) -> Bool {
        let spoken = inWords.filter { !TextCleaner.fillers.contains($0) }
        guard spoken.count >= 12 else { return true }
        let lower = input.lowercased()
        let corrected = correctionCues.contains { lower.contains($0) }
        let keep = corrected ? 0.45 : 0.75
        return Double(outWords.count) >= keep * Double(spoken.count)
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
