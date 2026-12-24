import Foundation
import KindlingCore
import KindlingSpeech

// Usage: kindling-transcribe <sound file> [--expect "right answer" --max-wer 0.1]
// Prints the transcript. With --expect, exits 1 if the word error rate is too high.

let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write(Data("usage: kindling-transcribe <file> [--expect TEXT --max-wer N]\n".utf8))
    exit(2)
}
func value(after flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let url = URL(fileURLWithPath: args[1])
let transcriber = Transcriber()
let start = Date()
do {
    try await transcriber.prepare()
    let loaded = Date()
    let samples = try Transcriber.loadSamples(from: url)
    let text = try await transcriber.transcribe(samples)
    let done = Date()
    print(text)
    if args.contains("--clean") { print("cleaned: " + TextCleaner.clean(text)) }
    if args.contains("--smart") {
        print("apple model: \(AppleCleaner.status)")
        print("smart: " + (await AppleCleaner.polish(TextCleaner.clean(text)) ?? "(no result, rules would be used)"))
    }
    let audioSeconds = Double(samples.count) / AudioClip.sampleRate
    let took = done.timeIntervalSince(loaded)
    FileHandle.standardError.write(Data(String(format: "model load %.1fs, %.1fs of audio transcribed in %.2fs (%.0fx real time)\n",
        loaded.timeIntervalSince(start), audioSeconds, took, audioSeconds / max(took, 0.001)).utf8))

    if let expected = value(after: "--expect") {
        let maxWER = Double(value(after: "--max-wer") ?? "0.1") ?? 0.1
        // With --clean, score the cleaned text, so cleanup can't quietly drop words.
        let scored = args.contains("--clean") ? TextCleaner.clean(text) : text
        let wer = WordErrorRate.rate(reference: expected, hypothesis: scored)
        print(String(format: "word error rate%@: %.3f (allowed %.3f)", args.contains("--clean") ? " after cleanup" : "", wer, maxWER))
        exit(wer <= maxWER ? 0 : 1)
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
