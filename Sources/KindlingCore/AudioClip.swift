import Foundation

/// Collects 16 kHz mono samples for one dictation, the format the speech model wants.
/// Caps its length so a forgotten toggle can't eat memory.
public struct AudioClip: Sendable {
    public static let sampleRate: Double = 16_000
    /// Ten minutes at 16 kHz.
    public static let defaultMaxSamples = 16_000 * 60 * 10

    public private(set) var samples: [Float] = []
    public let maxSamples: Int
    /// True once the cap was hit and later audio was dropped.
    public private(set) var isFull = false

    public init(maxSamples: Int = AudioClip.defaultMaxSamples) {
        self.maxSamples = maxSamples
        samples.reserveCapacity(min(maxSamples, 16_000 * 30))
    }

    public var duration: Double { Double(samples.count) / Self.sampleRate }

    public mutating func append(_ chunk: [Float]) {
        let room = maxSamples - samples.count
        guard room > 0 else { isFull = true; return }
        if chunk.count > room {
            samples.append(contentsOf: chunk.prefix(room))
            isFull = true
        } else {
            samples.append(contentsOf: chunk)
        }
    }

    /// Too short to be real speech (a stray tap), so not worth transcribing.
    public var isTooShort: Bool { duration < 0.3 }
}

/// Loudness of a chunk of audio from 0 (silent) to 1 (very loud), for Ember to react to.
public enum AudioLevel {
    public static func level(of chunk: [Float]) -> Float {
        guard !chunk.isEmpty else { return 0 }
        var sum: Float = 0
        for s in chunk { sum += s * s }
        let rms = (sum / Float(chunk.count)).squareRoot()
        guard rms > 0 else { return 0 }
        // Map roughly -50 dB (quiet room) ... 0 dB (full scale) onto 0 ... 1.
        let db = 20 * log10(rms)
        return min(1, max(0, (db + 50) / 50))
    }
}
