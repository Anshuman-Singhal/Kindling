import XCTest
@testable import KindlingCore

final class WordListTests: XCTestCase {
    func testBareWordFixesCapitals() {
        let list = WordList(text: "Kindling\nMcAllister")
        XCTAssertEqual(list.apply(to: "ask mcallister about kindling."), "ask McAllister about Kindling.")
    }

    func testArrowsReplacePhrases() {
        let list = WordList(text: "cooper net -> Kubernetes\nsee eye = CI\nwhy see → YC")
        XCTAssertEqual(list.apply(to: "Deploy cooper net once see eye passes, then apply to why see."),
                       "Deploy Kubernetes once CI passes, then apply to YC.")
    }

    func testOnlyWholeWords() {
        let list = WordList(text: "art -> ART")
        XCTAssertEqual(list.apply(to: "Start the art class."), "Start the ART class.")
    }

    func testLongerPhrasesWin() {
        let list = WordList(text: "new york -> NY\nnew york times -> NYT")
        XCTAssertEqual(list.apply(to: "I read the new york times in new york."), "I read the NYT in NY.")
    }

    func testIgnoresNotesAndBlankLines() {
        let list = WordList(text: "# my names\n\n   \nZoë")
        XCTAssertEqual(list.entries.count, 1)
        XCTAssertEqual(list.apply(to: "Text zoë later."), "Text Zoë later.")
    }

    func testSpecialCharactersAreSafe() {
        let list = WordList(text: "c plus plus -> C++\nmoney -> $5")
        XCTAssertEqual(list.apply(to: "Learn c plus plus for money."), "Learn C++ for $5.")
    }
}
