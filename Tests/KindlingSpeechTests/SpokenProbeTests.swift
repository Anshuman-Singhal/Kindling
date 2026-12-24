import XCTest
@testable import KindlingCore
@testable import KindlingSpeech

/// Probe only: speaks many phrasings and prints what the speech model hears.
final class SpokenProbeTests: XCTestCase {
    func testProbe() async throws {
        let t = Transcriber()
        try await t.prepare()
        let voices = Self.run("/usr/bin/say", ["-v", "?"])
        print("VOICES\n\(voices)")
        var cases: [(String, String)] = []
        let cmds = ["delete that last sentence", "delete the last sentence", "delete last sentence", "scratch that", "delete that",
                    "delete that last part", "remove that last sentence", "erase that last sentence", "take out that last sentence",
                    "get rid of that last sentence", "strike that", "actually delete that last sentence", "please delete that last sentence",
                    "um delete that last sentence", "okay delete that last sentence", "wait no scratch that", "can you delete that last sentence"]
        for c in cmds {
            for (b, a) in [(0, 0), (200, 200), (500, 300), (1000, 700)] {
                cases.append(("cmd", "The meeting is on Thursday at noon [[slnc \(b)]] \(c) [[slnc \(a)]] the meeting moved to Friday"))
            }
            cases.append(("end", "Thanks for the notes. The budget is due on Monday [[slnc 200]] \(c)"))
            cases.append(("mid", "Thanks for the notes. The budget is due on Monday [[slnc 200]] \(c) [[slnc 200]] I will see you all next week"))
        }
        let mentions = [
            "I told my friend to delete that last sentence from his essay before he sent it",
            "I was using double tap mode and told it to delete that last sentence and it had some problems",
            "Can you delete that file before Friday", "Please strike that from the record",
            "There is an old helper function in the utils file. Delete that function and run the tests again",
            "I asked her to scratch that idea and it was a good call", "The delete that last sentence command is not working properly",
            "When I say delete that last sentence it should work", "We should delete that branch after the merge",
            "Open the settings page and delete the last row", "I scratched that car last year",
            "He said delete that last part but I kept it", "Go to the readme. Delete the last paragraph and add a new one",
        ]
        for m in mentions { cases.append(("mention", m)) }
        let words = [
            "I need eggs, milk and bread [[slnc 300]] delete that bread", "I need eggs, milk and bread [[slnc 300]] delete bread",
            "Tell Sam I will be really late tonight [[slnc 300]] delete the word really", "Let's meet on Thursday at noon [[slnc 300]] delete at noon",
            "Let's meet on Thursday at noon [[slnc 300]] delete that last word", "The plan is simple and very cheap [[slnc 300]] delete the last three words",
            "Bring the charger and the blue notebook [[slnc 300]] delete the part about the notebook", "Bring the charger and the blue notebook [[slnc 300]] delete the blue notebook",
            "First we ship. Then we rest. Then we party [[slnc 300]] delete the last two sentences",
        ]
        for w in words { cases.append(("words", w)) }
        let inline = [
            "let's meet Monday scratch that Tuesday", "let's meet Monday [[slnc 200]] scratch that [[slnc 200]] Tuesday", "let's meet Monday actually Tuesday",
            "let's meet Monday [[slnc 200]] actually Tuesday", "let's meet at two actually three", "let's meet Monday no wait Tuesday", "let's meet Monday I mean Tuesday",
            "send it by Thursday no wait by Wednesday and copy Sam on it", "let's meet Monday actually make it Tuesday", "It actually worked on Monday",
        ]
        for i in inline { cases.append(("inline", i)) }
        let fillers = [
            "Um I think we should uh ship it on Friday", "So um the thing is uh we need more time", "ummm I am not sure uhhh maybe later",
            "Ah that makes sense", "We could [[slnc 200]] uhh [[slnc 200]] move the launch [[slnc 200]] umm [[slnc 200]] to next week",
            "Er I guess so", "Hmm let me think about it", "The budget is [[slnc 300]] ah [[slnc 300]] about five thousand dollars", "mm hmm that works for me",
            "uh huh I agree with you", "eh it is fine", "I was uh uh thinking about um the uh the new design", "Uh [[slnc 400]] okay so um [[slnc 300]] let's start",
            "aah I see what you mean", "erm we might be late", "The team uh, um, wants to uh go", "oh um yes that is right",
            "So [[slnc 200]] um [[slnc 100]] uh [[slnc 200]] yeah the main point is uh speed",
        ]
        for f in fillers { cases.append(("filler", f)) }
        for voice in ["Samantha", "Daniel"] {
            for (i, c) in cases.enumerated() {
                if voice == "Daniel", c.0 == "cmd", i % 2 == 1 { continue }
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("p\(i).aiff")
                _ = Self.run("/usr/bin/say", ["-v", voice, "-r", "185", "-o", url.path, c.1])
                guard let samples = try? Transcriber.loadSamples(from: url), !samples.isEmpty else { print("NOAUDIO \(voice) \(c.1)"); continue }
                let raw = try await t.transcribe(samples)
                let times = await t.lastTimings.map { "\($0.token)@\(String(format: "%.2f-%.2f", $0.start, $0.end))" }.joined(separator: " ")
                print("PROBE|\(voice)|\(c.0)|\(c.1)|\(raw)|\(TextCleaner.clean(raw))|\(times)")
            }
        }
    }

    static func run(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        try? p.run()
        let d = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: d, as: UTF8.self)
    }
}
