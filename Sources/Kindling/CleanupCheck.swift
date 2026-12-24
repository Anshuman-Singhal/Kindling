import Foundation
import KindlingCore
import KindlingSpeech

/// Prints what Apple's model makes of each sample with each way of asking it,
/// whether the safety check took it, how far it is from the expected text, and
/// how long it took. No window, no pasting.
enum CleanupCheck {
    static func run(_ args: [String]) async {
        print("Apple model: \(AppleCleaner.status)")
        var samples = CleanupSamples.thorough
        if let i = args.firstIndex(of: "--cleanup-check"), i + 1 < args.count, !args[i + 1].hasPrefix("--") {
            samples = [.init(name: "Your text", said: args[i + 1], expected: "")]
        }
        var totals: [AppleCleaner.Strategy: (distance: Double, taken: Int, seconds: Double)] = [:]
        for sample in samples {
            print("\n== \(sample.name)")
            print("said:      \(sample.said)")
            if !sample.expected.isEmpty { print("expected:  \(sample.expected)") }
            print("rules:     \(TextCleaner.clean(sample.said, thorough: true))")
            for strategy in AppleCleaner.Strategy.allCases {
                let start = Date()
                let result = await AppleCleaner.run(sample.said, thorough: true, strategy: strategy)
                let seconds = Date().timeIntervalSince(start)
                let name = strategy.rawValue.padding(toLength: 16, withPad: " ", startingAt: 0)
                guard let result else {
                    print("\(name) (no answer)")
                    continue
                }
                let distance = sample.expected.isEmpty ? 0
                    : WordErrorRate.rate(reference: sample.expected, hypothesis: result.output)
                print(String(format: "%@ %.2fs  distance %.2f  %@", name, seconds, distance, result.accepted ? "taken" : "TURNED AWAY"))
                print("    \(result.output)")
                var t = totals[strategy] ?? (0, 0, 0)
                t.distance += distance
                t.taken += result.accepted ? 1 : 0
                t.seconds += seconds
                totals[strategy] = t
            }
        }
        print("\n== Summary (\(samples.count) samples; lower distance is better; Thorough in the app uses rules+examples)")
        for strategy in AppleCleaner.Strategy.allCases {
            guard let t = totals[strategy] else { continue }
            let n = Double(samples.count)
            print(String(format: "%@ avg distance %.2f, taken %d of %d, avg %.2fs",
                         strategy.rawValue.padding(toLength: 16, withPad: " ", startingAt: 0),
                         t.distance / n, t.taken, samples.count, t.seconds / n))
        }
    }
}
