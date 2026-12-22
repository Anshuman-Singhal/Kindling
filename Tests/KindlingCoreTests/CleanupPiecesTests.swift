import XCTest
@testable import KindlingCore

/// Long dictations are cleaned piece by piece, and the model sees worked examples.
final class CleanupPiecesTests: XCTestCase {
    func testSplitsIntoSentences() {
        XCTAssertEqual(SmartCleanup.sentences("We switched to Opus 5.6, so check it. Is anything left? Yes!"),
                       ["We switched to Opus 5.6, so check it.", "Is anything left?", "Yes!"])
        XCTAssertEqual(SmartCleanup.sentences("no punctuation at all"), ["no punctuation at all"])
    }

    func testGroupsWholeSentencesIntoPieces() {
        let pieces = SmartCleanup.chunks(CleanupSamples.thorough[0].said)
        XCTAssertGreaterThan(pieces.count, 2)
        for piece in pieces { XCTAssertLessThanOrEqual(WordErrorRate.words(piece).count, 40, piece) }
        XCTAssertEqual(pieces.joined(separator: " "), CleanupSamples.thorough[0].said)
    }

    func testShortDictationIsOnePiece() {
        XCTAssertEqual(SmartCleanup.chunks("let's meet Monday, actually make it Tuesday"), ["let's meet Monday, actually make it Tuesday"])
    }

    func testATakeBackStaysWithTheSentenceBeforeIt() {
        let long = String(repeating: "we should send the slides to the whole team ", count: 3) + "on Monday."
        let pieces = SmartCleanup.chunks(long + " Actually scratch that, send them Tuesday.")
        XCTAssertEqual(pieces.count, 1)
    }

    func testExamplePromptEndsWithTheDictation() {
        let prompt = SmartCleanup.examplePrompt(for: "see you there")
        XCTAssertTrue(prompt.hasSuffix("Dictated: see you there\nFinal:"))
        XCTAssertTrue(prompt.contains("Let's do lunch Thursday."))
        XCTAssertEqual(SmartCleanup.unwrap("Final: See you there."), "See you there.")
    }

    func testExamplesAreNotTheSamples() {
        let prompt = SmartCleanup.examplePrompt(for: "")
        for phrase in ["proposed actually", "Karman", "where just where", "started to what", "Priya", "signup page"] {
            XCTAssertFalse(prompt.contains(phrase), phrase)
        }
    }

    func testSafetyCheckTakesTheExampleAnswers() {
        for example in SmartCleanup.examples {
            XCTAssertTrue(SmartCleanup.accept(input: example.said, output: example.final, thorough: true), example.said)
        }
    }
}
