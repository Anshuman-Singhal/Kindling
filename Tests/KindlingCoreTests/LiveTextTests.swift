import XCTest
@testable import KindlingCore

final class LiveTextTests: XCTestCase {
    func testTooShortGivesNothing() {
        XCTAssertNil(LiveText.window([Float](repeating: 0, count: 8_000)))
    }

    func testShortRecordingIsReadWhole() {
        let samples = [Float](repeating: 0.1, count: 32_000)
        XCTAssertEqual(LiveText.window(samples)?.count, 32_000)
    }

    func testLongRecordingKeepsOnlyTheNewestTwentySeconds() {
        var samples = [Float](repeating: 0, count: 16_000 * 30)
        samples[samples.count - 1] = 1
        let window = LiveText.window(samples)
        XCTAssertEqual(window?.count, 16_000 * 20)
        XCTAssertEqual(window?.last, 1)
    }

    func testShortTextIsShownAsIs() {
        XCTAssertEqual(LiveText.display("  hello there \n"), "hello there")
    }

    func testLongTextShowsTheNewestWordsWholeWithEllipsis() {
        let text = (1...40).map { "word\($0)" }.joined(separator: " ")
        let shown = LiveText.display(text, maxCharacters: 30)
        XCTAssertTrue(shown.hasPrefix("…word"))
        XCTAssertTrue(shown.hasSuffix("word40"))
        XCTAssertLessThanOrEqual(shown.count, 31)
    }

    func testLongTextIsKeptWholeInTheBox() {
        let text = (1...60).map { "word\($0)" }.joined(separator: " ")
        XCTAssertEqual(LiveText.display(text), text)
    }

    func testNothingIsLockedInEarly() {
        let samples = [Float](repeating: 0.2, count: 16_000 * 20)
        XCTAssertNil(LiveText.nextCommit(samples, committedUpTo: 0))
    }

    func testLongStretchIsCutAtTheQuietestMoment() {
        var samples = [Float](repeating: 0.3, count: 16_000 * 30)
        // A pause at 17 s.
        for i in (16_000 * 17)..<(16_000 * 17 + 3_200) { samples[i] = 0 }
        guard let cut = LiveText.nextCommit(samples, committedUpTo: 0) else { return XCTFail("expected a cut") }
        XCTAssertGreaterThanOrEqual(cut, 16_000 * 17)
        XCTAssertLessThanOrEqual(cut, 16_000 * 17 + 3_200)
    }

    func testCutsCountFromWhatIsAlreadyKept() {
        let samples = [Float](repeating: 0.3, count: 16_000 * 40)
        XCTAssertNil(LiveText.nextCommit(samples, committedUpTo: 16_000 * 20))
        let cut = LiveText.nextCommit(samples, committedUpTo: 16_000 * 10)
        XCTAssertNotNil(cut)
        XCTAssertGreaterThanOrEqual(cut ?? 0, 16_000 * 22)
        XCTAssertLessThanOrEqual(cut ?? 0, 16_000 * 32)
    }
}

final class SendPauseTests: XCTestCase {
    func testSendOnlyAfterAPause() {
        let talking = (0..<16_000).map { i in Float(sin(Double(i) * 0.05) * 0.3) }
        let quiet = [Float](repeating: 0.0005, count: 16_000)
        XCTAssertTrue(LiveText.endsInSilence(talking + quiet))
        XCTAssertFalse(LiveText.endsInSilence(quiet + talking))
        XCTAssertFalse(LiveText.endsInSilence([Float](repeating: 0, count: 100)))
    }
}
