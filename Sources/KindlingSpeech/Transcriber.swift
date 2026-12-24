import AVFoundation
import Foundation
import FluidAudio
import KindlingCore

/// Turns 16 kHz mono audio into text on this Mac with Parakeet (English model).
/// The model downloads once on first use, then loads from disk.
public actor Transcriber {
    private var manager: AsrManager?
    public private(set) var lastTimings: [(token: String, start: Double, end: Double)] = []
    /// One transcription at a time. An actor lets a second call start while the
    /// first is waiting on the model, and two runs sharing the model can mix up
    /// their results. The live preview and the final pass would do exactly that.
    private var busy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    private func takeTurn() async {
        if busy {
            await withCheckedContinuation { waiting.append($0) }
        } else {
            busy = true
        }
    }

    private func endTurn() {
        if waiting.isEmpty { busy = false } else { waiting.removeFirst().resume() }
    }

    public init() {}

    public var isReady: Bool { manager != nil }

    /// Downloads (first time only) and loads the speech model.
    public func prepare() async throws {
        guard manager == nil else { return }
        let models = try await AsrModels.downloadAndLoad(version: .v2)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        self.manager = manager
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        try await prepare()
        await takeTurn()
        defer { endTurn() }
        guard let manager else { return "" }
        var decoderState = TdtDecoderState.make()
        let result = try await manager.transcribe(samples, decoderState: &decoderState)
        lastTimings = (result.tokenTimings ?? []).map { ($0.token, $0.startTime, $0.endTime) }
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Reads any sound file macOS can open and converts it to 16 kHz mono.
    public static func loadSamples(from url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AudioClip.sampleRate,
                                   channels: 1, interleaved: false)!
        guard let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                           frameCapacity: AVAudioFrameCount(file.length)),
              let converter = AVAudioConverter(from: file.processingFormat, to: target) else {
            throw NSError(domain: "Kindling", code: 2, userInfo: [NSLocalizedDescriptionKey: "Can't read \(url.lastPathComponent)"])
        }
        try file.read(into: input)
        let ratio = target.sampleRate / file.processingFormat.sampleRate
        let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(input.frameLength) * ratio) + 1024)!
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return input
        }
        if let error { throw error }
        return Array(UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength)))
    }
}
