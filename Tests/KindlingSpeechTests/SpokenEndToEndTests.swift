import XCTest
@testable import KindlingCore
@testable import KindlingSpeech

/// The whole path, out loud: macOS speaks a line, the real speech model hears it, and the
/// rules clean it. Pauses are set in milliseconds, down to none at all. Only words are
/// compared, since where the speech model puts its commas is its own business.
final class SpokenEndToEndTests: XCTestCase {
    private static let transcriber = Transcriber()

    private struct Line {
        let spoken: String
        let expected: String
        var voice = "Samantha"
    }

    func testCommandsAtEveryPause() async throws {
        let commands = ["delete that last sentence", "delete last sentence", "delete that last part", "scratch that", "delete that",
                        "um delete that last sentence", "okay remove that last sentence"]
        var lines: [Line] = []
        for (i, command) in commands.enumerated() {
            for (before, after) in [(0, 0), (200, 150), (700, 400)] {
                lines.append(Line(spoken: "Thanks for the notes. The budget is due on Monday \(pause(before)) \(command) \(pause(after)) the budget is due on Friday",
                                  expected: "thanks for the notes the budget is due on friday", voice: i % 2 == 0 ? "Samantha" : "Daniel"))
            }
        }
        try await check("spoken commands", lines, atLeast: 0.95)
    }

    func testNamedWordsAndSwaps() async throws {
        try await check("spoken named words and swaps", [
            Line(spoken: "I need eggs, milk and bread \(pause(300)) delete that bread", expected: "i need eggs and milk"),
            Line(spoken: "Tell Sam I will be really late tonight \(pause(300)) delete the word really", expected: "tell sam i will be late tonight"),
            Line(spoken: "First we ship. Then we rest. Then we party \(pause(300)) delete the last two sentences", expected: "first we ship"),
            Line(spoken: "let's meet Monday scratch that Tuesday", expected: "let's meet tuesday"),
            Line(spoken: "let's meet Monday actually Tuesday", expected: "let's meet tuesday"),
            Line(spoken: "let's meet Monday no wait Tuesday", expected: "let's meet tuesday", voice: "Daniel"),
            Line(spoken: "send it by Thursday no wait by Wednesday and copy Sam on it", expected: "send it by wednesday and copy sam on it"),
        ], atLeast: 0.85)
    }

    /// Talking about deleting never deletes: every word heard is still there.
    func testMentionsStay() async throws {
        for spoken in ["I told my friend to delete that last sentence from his essay before he sent it",
                       "When I say delete that last sentence it should work", "We should delete that branch after the merge",
                       "There is an old helper function in the utils file. Delete that function and run the tests again",
                       "Go to the readme. Delete the last paragraph and add a new one", "He said delete that last part but I kept it"] {
            let heard = try await hear(spoken, voice: "Samantha")
            XCTAssertEqual(WordErrorRate.words(TextCleaner.clean(heard)), WordErrorRate.words(heard))
        }
    }

    func testNoFillerSurvives() async throws {
        for spoken in ["Um I think we should uh ship it on Friday", "We could \(pause(200)) uhh \(pause(200)) move the launch \(pause(200)) umm to next week",
                       "So um the thing is uh we need more time", "Ah that makes sense", "uh huh I agree with you", "The team uh, um, wants to uh go"] {
            for voice in ["Samantha", "Daniel"] {
                let heard = try await hear(spoken, voice: voice)
                let left = SpokenWords.split(TextCleaner.clean(heard)).filter { Fillers.isFiller($0.text) }
                XCTAssertTrue(left.isEmpty, "\(heard) → \(TextCleaner.clean(heard))")
            }
        }
    }

    /// Double-tap: the box re-reads the growing audio. What it shows last is what gets pasted.
    func testLiveBoxEndsOnThePastedText() async throws {
        let samples = try audio("Thanks for the notes. The budget is due on Monday \(pause(200)) delete that last sentence \(pause(200)) the budget is due on Friday",
                                voice: "Samantha")
        let step = Int(LiveText.interval * AudioClip.sampleRate)
        var box = ""
        for end in stride(from: step, to: samples.count, by: step) + [samples.count] {
            box = TextCleaner.clean(try await Self.transcriber.transcribe(Array(samples[..<end])))
        }
        let pasted = TextCleaner.clean(try await Self.transcriber.transcribe(samples))
        XCTAssertEqual(box, pasted)
        XCTAssertEqual(WordErrorRate.words(pasted), WordErrorRate.words("thanks for the notes the budget is due on friday"))
    }

    // MARK: Speaking and hearing

    private func pause(_ milliseconds: Int) -> String { "[[slnc \(milliseconds)]]" }

    private func check(_ name: String, _ lines: [Line], atLeast: Double) async throws {
        var misses: [String] = []
        for line in lines {
            let heard = try await hear(line.spoken, voice: line.voice)
            let got = TextCleaner.clean(heard)
            if WordErrorRate.words(got) != WordErrorRate.words(line.expected) {
                misses.append("said:  \(line.spoken)\nheard: \(heard)\ngot:   \(got)")
            }
        }
        let right = Double(lines.count - misses.count) / Double(lines.count)
        print("TALLY \(name): \(lines.count - misses.count) of \(lines.count)\n" + misses.joined(separator: "\n\n"))
        XCTAssertGreaterThanOrEqual(right, atLeast, misses.joined(separator: "\n\n"))
    }

    private func hear(_ spoken: String, voice: String) async throws -> String {
        try await Self.transcriber.transcribe(audio(spoken, voice: voice))
    }

    private func audio(_ spoken: String, voice: String) throws -> [Float] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".aiff")
        defer { try? FileManager.default.removeItem(at: url) }
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-v", voice, "-r", "185", "-o", url.path, spoken]
        try say.run()
        say.waitUntilExit()
        return try Transcriber.loadSamples(from: url)
    }
}
