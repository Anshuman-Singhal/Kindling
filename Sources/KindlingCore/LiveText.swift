import Foundation

/// Rules for the live preview shown while you dictate in double-tap mode.
/// The preview is only for your eyes; the final text is still written once,
/// from the whole recording, when you stop.
public enum LiveText {
    /// How often the preview refreshes, in seconds.
    public static let interval: Double = 1.2
    /// Only the most recent stretch of audio is re-read, so the cost stays flat on long dictations.
    public static let maxSeconds: Double = 20
    /// Below this there is nothing worth showing yet.
    public static let minSeconds: Double = 0.6

    /// The trailing slice of audio to read for the preview, or nil if it's too short.
    public static func window(_ samples: [Float], sampleRate: Double = AudioClip.sampleRate) -> [Float]? {
        guard Double(samples.count) >= minSeconds * sampleRate else { return nil }
        let keep = Int(maxSeconds * sampleRate)
        return samples.count > keep ? Array(samples.suffix(keep)) : samples
    }

    /// The text to show: the newest words, cut at a word boundary, with "…" in front when cut.
    public static func display(_ text: String, maxCharacters: Int = 90) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
        guard trimmed.count > maxCharacters else { return trimmed }
        var tail = String(trimmed.suffix(maxCharacters))
        if let space = tail.firstIndex(of: " ") {
            tail = String(tail[tail.index(after: space)...])
        }
        return "…" + tail
    }
}
