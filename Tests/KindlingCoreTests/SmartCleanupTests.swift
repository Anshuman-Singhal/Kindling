import XCTest
@testable import KindlingCore

final class SmartCleanupTests: XCTestCase {
    func testAcceptsARealEdit() {
        XCTAssertTrue(SmartCleanup.accept(
            input: "Let's meet Monday, actually wait, no, make that Tuesday at three.",
            output: "Let's meet Tuesday at three."))
    }

    func testRejectsChattyAnswers() {
        XCTAssertFalse(SmartCleanup.accept(input: "send the report", output: "Here is the cleaned text: Send the report."))
        XCTAssertFalse(SmartCleanup.accept(input: "what time is it", output: "Sure! It's 3 PM."))
    }

    func testRejectsInventedText() {
        XCTAssertFalse(SmartCleanup.accept(
            input: "thanks for the notes",
            output: "Thank you so much for the wonderful and detailed notes you shared with the whole team yesterday."))
    }

    func testRejectsEmpty() {
        XCTAssertFalse(SmartCleanup.accept(input: "hello", output: "  "))
    }

    func testUnwrapsQuotesAndLabels() {
        XCTAssertEqual(SmartCleanup.unwrap("\"Send it Tuesday.\""), "Send it Tuesday.")
        XCTAssertEqual(SmartCleanup.unwrap("Final text: Send it Tuesday."), "Send it Tuesday.")
    }
}
