import AVFoundation
import KindlingCore

/// Records the microphone into a 16 kHz mono clip, only between start() and stop().
/// The audio engine is fully torn down when idle, so the mic indicator goes off
/// and no power is used between dictations.
final class Recorder: @unchecked Sendable {
    /// Called on the main thread about 20 times a second with the loudness (0...1).
    var onLevel: (@MainActor (Float) -> Void)?

    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var converter: AVAudioConverter?
    private var clip = AudioClip()
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                             sampleRate: AudioClip.sampleRate,
                                             channels: 1, interleaved: false)!

    static func askForMicrophoneAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    static var hasMicrophoneAccess: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    func start() throws {
        stopEngine()
        lock.withLock { clip = AudioClip() }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw NSError(domain: "Kindling", code: 1, userInfo: [NSLocalizedDescriptionKey: "Can't read this microphone's audio format."])
        }
        self.converter = converter

        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            self?.receive(buffer)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    /// What has been recorded so far, without stopping.
    func snapshot() -> [Float] {
        lock.withLock { clip.samples }
    }

    /// Stops the mic and hands back what was recorded. The recording is handed
    /// over only once, so a stray second stop can never type the same words again.
    func stop() -> AudioClip {
        stopEngine()
        return lock.withLock {
            let recorded = clip
            clip = AudioClip()
            return recorded
        }
    }

    private func stopEngine() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        converter = nil
    }

    private func receive(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let data = out.floatChannelData else { return }
        let chunk = Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
        lock.withLock { clip.append(chunk) }

        let level = AudioLevel.level(of: chunk)
        if let onLevel {
            DispatchQueue.main.async { MainActor.assumeIsolated { onLevel(level) } }
        }
    }
}
