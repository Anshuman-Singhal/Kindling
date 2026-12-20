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
    - Keep the user's own words, tone and meaning. Do not add, answer, summarize or reply.
    """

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
        return outWords.isEmpty || Double(new) / Double(outWords.count) <= 0.34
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
