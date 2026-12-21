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

    func testNewLinesBecomeSpaces() {
        XCTAssertEqual(LiveText.display("one\ntwo"), "one two")
    }
}
