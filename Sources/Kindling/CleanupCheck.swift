import Foundation
import KindlingCore
import KindlingSpeech

/// Prints what Apple's model makes of each sample, whether the safety check
/// took it, and how far it is from the expected text. No window, no pasting.
enum CleanupCheck {
    static func run(_ args: [String]) async {
        print("Apple model: \(AppleCleaner.status)")
        var samples = CleanupSamples.thorough
        if let i = args.firstIndex(of: "--cleanup-check"), i + 1 < args.count, !args[i + 1].hasPrefix("--") {
            samples = [.init(name: "Your text", said: args[i + 1], expected: "")]
        }
        for sample in samples {
            print("\n== \(sample.name)")
            print("said:     \(sample.said)")
            let rules = TextCleaner.clean(sample.said, thorough: true)
            guard let result = await AppleCleaner.run(sample.said, thorough: true) else {
                print("model:    (no answer; rules alone give) \(rules)")
                continue
            }
            print("model:    \(result.output)")
            print("accepted: \(result.accepted ? "yes" : "no, so Kindling would paste the rules-only text: \(rules)")")
            if !sample.expected.isEmpty {
                print("expected: \(sample.expected)")
                print(String(format: "distance from expected: %.2f (0 is a match)",
                             WordErrorRate.rate(reference: sample.expected, hypothesis: result.output)))
            }
        }
    }
}
