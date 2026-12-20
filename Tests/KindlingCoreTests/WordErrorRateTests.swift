import XCTest
@testable import KindlingCore

final class WordErrorRateTests: XCTestCase {
    func testIdenticalIsZeroIgnoringCaseAndPunctuation() {
        XCTAssertEqual(WordErrorRate.rate(reference: "Hello, world.", hypothesis: "hello world"), 0)
    }

    func testOneWrongWordOutOfFour() {
        XCTAssertEqual(WordErrorRate.rate(reference: "see you at three", hypothesis: "see you at tree"), 0.25)
    }

    func testMissingAndExtraWords() {
        XCTAssertEqual(WordErrorRate.rate(reference: "a b c d", hypothesis: "a c d e"), 0.5)
    }

    func testEmptyCases() {
        XCTAssertEqual(WordErrorRate.rate(reference: "", hypothesis: ""), 0)
        XCTAssertEqual(WordErrorRate.rate(reference: "", hypothesis: "oops"), 1)
        XCTAssertEqual(WordErrorRate.rate(reference: "two words", hypothesis: ""), 1)
    }

    func testKeepsApostrophes() {
        XCTAssertEqual(WordErrorRate.words("Don't stop"), ["don't", "stop"])
    }
}
