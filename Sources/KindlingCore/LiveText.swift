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

    /// Once this much audio hasn't been locked in yet, lock in a stretch of it.
    public static let commitAfterSeconds: Double = 25
    /// The locked-in stretch ends at the quietest moment between these two marks,
    /// so a word is never cut in half.
    public static let commitWindow: ClosedRange<Double> = 12...22

    /// Long dictations are read in pieces: older audio is transcribed once and kept,
    /// and only the newest stretch is re-read on each refresh, so the cost stays flat.
    /// Returns where the next kept piece should end, or nil if it's not time yet.
    public static func nextCommit(_ samples: [Float], committedUpTo start: Int,
                                  sampleRate: Double = AudioClip.sampleRate) -> Int? {
        let pending = samples.count - start
        guard pending > 0, Double(pending) > commitAfterSeconds * sampleRate else { return nil }
        let frame = Int(0.1 * sampleRate)
        let from = start + Int(commitWindow.lowerBound * sampleRate)
        let to = min(samples.count - frame, start + Int(commitWindow.upperBound * sampleRate))
        guard from < to else { return start + Int(commitWindow.upperBound * sampleRate) }
        var best = from, bestEnergy = Float.greatestFiniteMagnitude
        var i = from
        while i <= to {
            var energy: Float = 0
            for s in samples[i..<(i + frame)] { energy += s * s }
            if energy < bestEnergy { bestEnergy = energy; best = i }
            i += frame / 2
        }
        return best + frame / 2
    }

    /// Whether the last moment of audio is quiet, i.e. you paused. A spoken
    /// "send it" only counts once you've stopped talking, so "send it to Maya"
    /// never sends halfway through.
    public static func endsInSilence(_ samples: [Float], seconds: Double = 0.5,
                                     sampleRate: Double = AudioClip.sampleRate) -> Bool {
        let n = Int(seconds * sampleRate)
        guard samples.count >= n else { return false }
        return AudioLevel.level(of: Array(samples.suffix(n))) < 0.3
    }

    /// The text to show: the newest words, cut at a word boundary, with "…" in front when cut.
    public static func display(_ text: String, maxCharacters: Int = 1500) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxCharacters else { return trimmed }
        var tail = String(trimmed.suffix(maxCharacters))
        if let space = tail.firstIndex(of: " ") {
            tail = String(tail[tail.index(after: space)...])
        }
        return "…" + tail
    }
}
