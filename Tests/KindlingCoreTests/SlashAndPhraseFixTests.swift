import XCTest
@testable import KindlingCore

final class SlashAndPhraseFixTests: XCTestCase {
    func testSpokenSlashBecomesASlash() {
        XCTAssertEqual(TextCleaner.clean("N slash A"), "N/A")
        XCTAssertEqual(TextCleaner.clean("the status is n slash a for now"), "The status is N/A for now")
        XCTAssertEqual(TextCleaner.clean("you can pay by card and slash or cash"), "You can pay by card and/or cash")
        XCTAssertEqual(TextCleaner.clean("open src slash app slash main"), "Open src/app/main")
        XCTAssertEqual(TextCleaner.clean("we ran an A forward slash B test"), "We ran an A/B test")
    }

    func testSlashAloneStays() {
        XCTAssertEqual(TextCleaner.clean("slash"), "Slash")
    }

    func testOffersToLearnAFewWordsFixedIntoOne() {
        let found = CorrectionFinder.find(pasted: "Status: N slash a", before: "Status: N slash a", after: "Status: N/A")
        XCTAssertEqual(found, [.init(heard: "N slash a", written: "N/A")])
        let joined = CorrectionFinder.find(pasted: "ask the cal she team", before: "ask the cal she team", after: "ask the Kalshi team")
        XCTAssertEqual(joined, [.init(heard: "cal she", written: "Kalshi")])
    }

    func testAPhraseRewriteIsNotAFix() {
        XCTAssertEqual(CorrectionFinder.find(pasted: "see you next Tuesday", before: "see you next Tuesday",
                                             after: "see you Friday"), [])
        // Number words turned into digits are formatting, not a word to learn.
        XCTAssertEqual(CorrectionFinder.find(pasted: "twenty five people", before: "twenty five people", after: "25 people"), [])
    }

    func testLearnedPhraseIsApplied() {
        let list = WordList(text: WordList.adding(.init(heard: "N slash a", written: "N/A"), to: ""))
        XCTAssertEqual(list.apply(to: "Status: N slash a"), "Status: N/A")
    }
}
