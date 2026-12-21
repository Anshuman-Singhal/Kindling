import XCTest
@testable import KindlingCore

final class SendCommandTests: XCTestCase {
    func testSendItAtTheEnd() {
        let r = TextCleaner.takeSendCommand("Sounds good, see you at five. Send it.")
        XCTAssertEqual(r.text, "Sounds good, see you at five.")
        XCTAssertTrue(r.send)
        XCTAssertTrue(TextCleaner.takeSendCommand("on my way, press enter").send)
    }

    func testRulesKeepActuallyInNormalSentences() {
        XCTAssertEqual(TextCleaner.clean("I actually think the plan is great."), "I actually think the plan is great.")
        XCTAssertEqual(TextCleaner.clean("Wait until Friday, then call me."), "Wait until Friday, then call me.")
        XCTAssertEqual(TextCleaner.clean("Let's do Monday. Actually, scratch that, let's do Tuesday."), "Let's do Tuesday.")
    }

    func testSendItOnItsOwnJustPressesReturn() {
        for spoken in ["Send it.", "send it", "Sent it.", "Okay, send it.", "Um, send.", "And send it now.", "Press enter."] {
            let r = TextCleaner.takeSendCommand(spoken)
            XCTAssertTrue(r.send, spoken)
            XCTAssertEqual(r.text, "", spoken)
        }
    }

    func testSendItNowAtTheEnd() {
        let r = TextCleaner.takeSendCommand("See you there, send it now.")
        XCTAssertTrue(r.send)
        XCTAssertEqual(r.text, "See you there")
    }

    func testSentItInASentenceIsNotACommand() {
        XCTAssertFalse(TextCleaner.takeSendCommand("I already sent it.").send)
        XCTAssertFalse(TextCleaner.takeSendCommand("Did you send?").send)
    }

    func testOnlyAWholePhraseAtTheEnd() {
        XCTAssertFalse(TextCleaner.takeSendCommand("Please send it to Maya tomorrow.").send)
        XCTAssertFalse(TextCleaner.takeSendCommand("Watch the plane descend it").send)
        XCTAssertEqual(TextCleaner.takeSendCommand("Hello there.").text, "Hello there.")
    }
}

final class SmartCleanupStyleTests: XCTestCase {
    func testStyleIsAddedOnlyWhenSet() {
        XCTAssertEqual(SmartCleanup.instructions(style: "  "), SmartCleanup.instructions)
        XCTAssertTrue(SmartCleanup.instructions(style: "casual, no exclamation marks").contains("casual, no exclamation marks"))
        XCTAssertTrue(SmartCleanup.instructions.contains("numbered list"))
    }
}

final class EditModeTests: XCTestCase {
    func testRecognizesEditInstructions() {
        XCTAssertTrue(SmartCleanup.isEditInstruction("Make this friendlier"))
        XCTAssertTrue(SmartCleanup.isEditInstruction("can you translate this to Spanish"))
        XCTAssertTrue(SmartCleanup.isEditInstruction("Please shorten it to one sentence."))
    }

    func testOrdinaryDictationIsNotAnEdit() {
        XCTAssertFalse(SmartCleanup.isEditInstruction("Hi Maya, thanks for the notes."))
        XCTAssertFalse(SmartCleanup.isEditInstruction(""))
        XCTAssertFalse(SmartCleanup.isEditInstruction(String(repeating: "make it longer ", count: 20)))
    }

    func testEditGuard() {
        XCTAssertTrue(SmartCleanup.acceptEdit(original: "hey, send me that file", output: "Hi! Could you please send me that file?"))
        XCTAssertFalse(SmartCleanup.acceptEdit(original: "hey", output: "Sure! Here's a friendlier version: Hi!"))
        XCTAssertFalse(SmartCleanup.acceptEdit(original: "hey", output: ""))
        XCTAssertFalse(SmartCleanup.acceptEdit(original: "hi", output: String(repeating: "x", count: 1000)))
    }
}

final class DictationLogTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    func day(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + Double(n) * 86_400) }

    func testTotalsAndSpeed() {
        var log = DictationLog()
        log.add(.init(date: day(0), text: String(repeating: "word ", count: 150), seconds: 60), keepText: true, calendar: cal)
        XCTAssertEqual(log.totalWords, 150)
        XCTAssertEqual(log.wordsPerMinute, 150)
        // 150 words typed at 40 wpm ≈ 3.75 min, spoken in 1 min → about 3 minutes saved.
        XCTAssertEqual(log.minutesSaved, 3)
    }

    func testHistoryCanBeOffButStatsStillCount() {
        var log = DictationLog()
        log.add(.init(date: day(0), text: "private note", seconds: 2), keepText: false, calendar: cal)
        XCTAssertTrue(log.entries.isEmpty)
        XCTAssertEqual(log.totalWords, 2)
    }

    func testHistoryIsCappedNewestFirst() {
        var log = DictationLog()
        for i in 0..<(DictationLog.maxEntries + 5) {
            log.add(.init(date: day(0), text: "n\(i)", seconds: 1), keepText: true, calendar: cal)
        }
        XCTAssertEqual(log.entries.count, DictationLog.maxEntries)
        XCTAssertEqual(log.entries.first?.text, "n\(DictationLog.maxEntries + 4)")
    }

    func testStreak() {
        var log = DictationLog()
        for d in [0, 1, 2, 4, 5] {
            log.add(.init(date: day(d), text: "hi", seconds: 1), keepText: false, calendar: cal)
        }
        XCTAssertEqual(log.streak(today: day(5), calendar: cal), 2)
        XCTAssertEqual(log.streak(today: day(6), calendar: cal), 2, "yesterday still counts until today ends")
        XCTAssertEqual(log.streak(today: day(7), calendar: cal), 0)
        XCTAssertEqual(log.streak(today: day(2), calendar: cal), 3)
    }

    func testSavesAndLoads() throws {
        var log = DictationLog()
        log.add(.init(date: day(0), text: "hello world", seconds: 1.5), keepText: true, calendar: cal)
        let back = try JSONDecoder().decode(DictationLog.self, from: JSONEncoder().encode(log))
        XCTAssertEqual(back, log)
    }
}
