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

    func testRejectsASummaryOfALongDictation() {
        let said = "So I wanted to give everyone a quick update on the move. The truck is booked for Saturday morning at nine. Sam is bringing boxes on Friday night, and we still need someone to pick up the keys from the old landlord."
        XCTAssertFalse(SmartCleanup.accept(input: said, output: "The truck is booked for Saturday at nine."))
        XCTAssertTrue(SmartCleanup.accept(input: said, output: said))
    }

    func testAllowsABigCutWhenTheSpeakerTookSomethingBack() {
        let said = "Tell the team the launch is on Monday and the press release goes out at noon with the new pricing, actually scratch that, the launch is Tuesday."
        XCTAssertTrue(SmartCleanup.accept(input: said, output: "Tell the team the launch is Tuesday."))
    }

    func testActuallyInANormalSentenceProtectsNothing() {
        let said = "I actually loved the movie last night. The ending was great and the music was even better, so we should all go again on Friday."
        XCTAssertFalse(SmartCleanup.accept(input: said, output: "The ending was great."))
        XCTAssertTrue(SmartCleanup.accept(input: said, output: said))
    }

    func testRejectsRewording() {
        XCTAssertFalse(SmartCleanup.accept(input: "we're having two different conversations right now",
                                           output: "Two different conversations are happening right now."))
        XCTAssertTrue(SmartCleanup.accept(input: "we're having two different conversations right now",
                                          output: "We're having two different conversations right now."))
    }

    func testModelOnlyRunsWhenThereIsSomethingToDo() {
        XCTAssertFalse(SmartCleanup.needsModel("we're having two different conversations right now"))
        XCTAssertTrue(SmartCleanup.needsModel("meet Monday, actually no, Tuesday"))
        XCTAssertTrue(SmartCleanup.needsModel("it costs five thousand dollars"))
        XCTAssertTrue(SmartCleanup.needsModel("first the eggs, second the flour"))
        XCTAssertTrue(SmartCleanup.needsModel("hello there", style: "casual"))
    }

    func testShortDictationsCanShrinkWithFormatting() {
        XCTAssertTrue(SmartCleanup.accept(input: "it costs five thousand dollars", output: "It costs $5,000."))
    }

    func testRejectsEmpty() {
        XCTAssertFalse(SmartCleanup.accept(input: "hello", output: "  "))
    }

    func testUnwrapsQuotesAndLabels() {
        XCTAssertEqual(SmartCleanup.unwrap("\"Send it Tuesday.\""), "Send it Tuesday.")
        XCTAssertEqual(SmartCleanup.unwrap("Final text: Send it Tuesday."), "Send it Tuesday.")
    }
}
