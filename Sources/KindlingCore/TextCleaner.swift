import Foundation

/// Fast, rule-based tidy-up of a raw transcript. Runs on every dictation, for the live
/// text box and the pasted text alike, with or without the AI model:
/// - turns "new line" and "new paragraph" into line breaks
/// - takes out filler sounds, however they're spelled (`Fillers`)
/// - follows spoken take-backs: "delete that last sentence", "Monday, actually Tuesday" (`TakeBacks`)
/// - collapses stutters ("the the" → "the")
/// - Thorough only: fixes false starts and forms proper sentences (`Sentences`)
/// - fixes spacing and capitals that the edits leave behind
public enum TextCleaner {
    /// Words that are fine to say twice in a row.
    static let okToRepeat: Set<String> = ["had", "that", "is", "very", "really", "so", "no", "bye", "ha"]

    /// Spoken endings that mean "paste, then press Return".
    static let sendPhrases = ["send it", "send that", "press enter", "hit enter", "press return", "hit return"]

    /// Said on their own, these just press Return (to send what's already typed).
    /// "sent it" is a common mishearing, but only counts when it's all you said.
    static let sendAlone: Set<String> = ["send", "sent", "send it", "sent it", "send this", "send that",
                                          "send message", "send the message", "enter", "press enter",
                                          "hit enter", "press return", "hit return", "send it now"]

    /// Takes a trailing "send it" off the end, and says whether it was there.
    /// If "send it" is all you said, the text comes back empty with send = true.
    public static func takeSendCommand(_ raw: String) -> (text: String, send: Bool) {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = t.last, ".!?,".contains(last) { t.removeLast() }

        // Just the command, maybe with a filler or "okay"/"and" in front.
        let words = t.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty && !Fillers.isFiller($0) }
        let lead: Set<String> = ["ok", "okay", "and", "then", "now", "please", "so"]
        let core = words.drop(while: { lead.contains($0) }).joined(separator: " ")
        if sendAlone.contains(core) { return ("", true) }

        if t.lowercased().hasSuffix(" now"), t.lowercased().hasSuffix("send it now") {
            t.removeLast(4)
        }
        let lower = t.lowercased()
        for phrase in sendPhrases where lower.hasSuffix(phrase) {
            let start = t.index(t.endIndex, offsetBy: -phrase.count)
            // Only a command said on its own counts: at the start, or right after a
            // comma or the end of a sentence. "Sounds good. Send it." sends;
            // "and I'll send it" or "descend it" don't.
            let before = t[..<start].trimmingCharacters(in: .whitespaces)
            if before.isEmpty || ",.!?".contains(before.last!) {
                var rest = String(t[..<start]).trimmingCharacters(in: .whitespaces)
                while let last = rest.last, ",".contains(last) { rest.removeLast() }
                return (rest, true)
            }
        }
        return (raw, false)
    }

    public static func clean(_ raw: String, thorough: Bool = false) -> String {
        var text = applyLineBreaks(raw)
        text = Fillers.remove(from: text)
        text = applySlashes(text)
        text = TakeBacks.apply(to: text)
        text = collapseStutters(text)
        if thorough {
            text = thoroughFixes(text)
            text = removeFillerPhrases(text)
            text = Sentences.form(text)
        }
        return tidy(text)
    }

    /// The last pass over the AI model's answer, so nothing it missed or brought back gets pasted.
    public static func finish(_ output: String) -> String {
        tidy(collapseStutters(Fillers.remove(from: output)))
    }

    /// Only the spoken take-backs, so tests can check them apart from the other steps.
    static func applyTakeBacks(_ raw: String) -> String {
        tidy(TakeBacks.apply(to: raw))
    }

    // MARK: Steps

    static func applyLineBreaks(_ text: String) -> String {
        var t = text
        t = replace(t, #",?\s*\bnew paragraph\b[,.]?\s*"#, with: "\n\n")
        t = replace(t, #",?\s*\bnew line\b[,.]?\s*"#, with: "\n")
        return t
    }

    /// Thorough's plain fixes, used before the AI model and without it. Apple's small
    /// model can't untangle these reliably, so rules do: "decided, or proposed actually,"
    /// → "proposed", "where just where are we" → "where are we", "And so I did" → "I did".
    static func thoroughFixes(_ text: String) -> String {
        var t = applyInlineSwaps(text)
        t = replace(t, #"\b([\p{L}']+)\s+(?:just|like)\s+\1\b"#, with: "$1")
        t = replace(t, #"(^|[.!?]\s+)and so\s+(?!on\b)"#, with: "$1")
        return t
    }

    /// "X, or Y actually," means Y replaces X. Y is up to five words; X starts at the nearest
    /// earlier copy of Y's first word ("the login page, or the signup page actually" → "the
    /// signup page"), or is the same number of words right before the comma.
    /// Stays inside one sentence.
    static func applyInlineSwaps(_ text: String) -> String {
        var words = SpokenWords.split(text)
        var i = 1
        while i < words.count {
            defer { i += 1 }
            guard words[i].key == "or", words[i - 1].trail == ",",
                  let actually = words.indices.dropFirst(i + 2).prefix(5).first(where: { words[$0].key == "actually" }),
                  !words[i..<actually].contains(where: \.pauses) else { continue }
            let new = words[(i + 1)..<actually].map(\.key)
            let sentence = Clauses.sentenceStart(words, before: i)
            guard let start = TakeBacks.replacedStart(new, in: words, from: sentence, to: i,
                                                      twoWordsFirst: false, maxByCount: 5) else { continue }
            let ending = words[actually].trail
            words[actually - 1].trail = ending == "," ? "" : ending
            words[actually - 1].breaks = words[actually].breaks
            words.remove(at: actually)
            words.removeSubrange(start...i)
            i = start
        }
        return SpokenWords.join(words)
    }

    /// Thorough cleanup, without the AI model: only the safe cases, where the
    /// phrase is set off by commas or opens the sentence, so "what kind of car"
    /// and "I like it" are never touched.
    static func removeFillerPhrases(_ text: String) -> String {
        var t = text
        let phrases = "you know|i mean|kind of|sort of|basically|literally|like|i guess"
        // ", you know," inside a sentence.
        t = replace(t, #"(?i),\s*(?:"# + phrases + #")\s*,"#, with: ",")
        // "Yeah, " / "So, " / "Like, " / "Basically, " opening a sentence.
        t = replace(t, #"(?i)(^|[.!?]\s+)(?:yeah|so|okay so|ok so|like|basically|well|you know|i mean)\s*,\s*"#, with: "$1")
        // ", you know." at the end of a sentence.
        t = replace(t, #"(?i),\s*(?:you know|i guess|basically)\s*([.!?])"#, with: "$1")
        // "but you know we should ask", "we were like really tired".
        t = replace(t, #"\b(and|but|so|because)\s+you know\s+(?=(?:i|we|you|he|she|they|it|let's)\b)"#, with: "$1 ")
        t = replace(t, #"\b(is|was|are|were|am|it's|i'm|we're|they're)\s+like\s+(?=(?:really|very|super|so|totally)\b)"#, with: "$1 ")
        return t
    }

    /// "N slash A" → "N/A", "and slash or" → "and/or", "A forward slash B" → "A/B".
    static func applySlashes(_ text: String) -> String {
        var t = replace(text, #"(?i)\bforward slash\b"#, with: "slash")
        // Repeat so chains like "a slash b slash c" all join.
        for _ in 0..<3 {
            t = replace(t, #"(?i)\b([\p{L}\p{N}]+)[ ,]+slash[ ,]+([\p{L}\p{N}]+)\b"#, with: "$1/$2")
        }
        // Single letters on both sides are an abbreviation: "n/a" → "N/A", "w/o" → "W/O".
        guard let letters = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}/])([\p{L}](?:/[\p{L}])+)(?![\p{L}\p{N}/])"#) else { return t }
        for match in letters.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let range = Range(match.range, in: t) else { continue }
            t.replaceSubrange(range, with: t[range].uppercased())
        }
        return t
    }

    /// "I I think" and "I, I think" → "I think". A comma only counts between small words,
    /// where a repeat is a stumble: "no, no" and "very, very" are said on purpose. So are digits ("555 555").
    static func collapseStutters(_ text: String) -> String {
        let small: Set<String> = ["i", "the", "a", "an", "we", "you", "they", "he", "she", "it", "to", "and", "but", "of", "in", "my", "if"]
        let words = SpokenWords.split(text)
        var out: [SpokenWord] = []
        for word in words {
            if let last = out.last, last.key == word.key, last.breaks.isEmpty, !okToRepeat.contains(word.key), SpokenWords.Kind.of(word.key) != .number,
               last.trail.isEmpty || (last.trail == "," && small.contains(word.key)) {
                out[out.count - 1].trail = word.trail
                out[out.count - 1].breaks = word.breaks
            } else {
                out.append(word)
            }
        }
        return out == words ? text : SpokenWords.join(out)
    }

    static func tidy(_ text: String) -> String {
        var t = text
        t = replace(t, #"[ \t]+"#, with: " ")
        // Not before a word: "run ./build" and ".env" keep their space.
        t = replace(t, #" +([,.!?;:])(?=[\s,.!?;:]|$)"#, with: "$1")
        t = replace(t, #"([,;:])(?:\s*[,;:])+"#, with: "$1")
        t = replace(t, #",\s*([.!?])"#, with: "$1")
        t = replace(t, #"^[\s,.;:]+"#, with: "")
        t = replace(t, #" *\n *"#, with: "\n")
        t = replace(t, #"\n{3,}"#, with: "\n\n")
        t = t.trimmingCharacters(in: .whitespaces)
        return capitalizeSentences(t)
    }

    /// Capitalizes the first letter of each sentence. A dot inside a word ("README.md", ".env") doesn't end one.
    static func capitalizeSentences(_ text: String) -> String {
        var result = ""
        var ended = false
        var capNext = true
        for ch in text {
            if ch.isWhitespace {
                capNext = capNext || ended || ch.isNewline
                result.append(ch)
            } else if capNext, ch.isLetter {
                result.append(contentsOf: ch.uppercased())
                capNext = false
            } else {
                result.append(ch)
                // Opening quotes and brackets wait for the letter; ".env" and "5" are the first word themselves.
                if !"\"“‘'([".contains(ch) { capNext = false }
            }
            if ".!?".contains(ch) { ended = true } else if !"\"”’')]".contains(ch) { ended = false }
        }
        return result
    }

    static func replace(_ text: String, _ pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
