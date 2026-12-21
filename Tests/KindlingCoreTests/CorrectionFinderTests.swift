import XCTest
@testable import KindlingCore

final class CorrectionFinderTests: XCTestCase {
    func testSpotsARespelledName() {
        let pasted = "Can you send this to Erjan by Friday? "
        let found = CorrectionFinder.find(pasted: pasted,
                                          before: "Notes\n" + pasted,
                                          after: "Notes\nCan you send this to Arjun by Friday? ")
        XCTAssertEqual(found, [.init(heard: "Erjan", written: "Arjun")])
    }

    func testSpotsCapitalFixes() {
        let found = CorrectionFinder.find(pasted: "I love kindling.", before: "I love kindling.", after: "I love Kindling.")
        XCTAssertEqual(found, [.init(heard: "kindling", written: "Kindling")])
    }

    func testIgnoresRewritesThatAreNotFixes() {
        let found = CorrectionFinder.find(pasted: "See you Tuesday.", before: "See you Tuesday.", after: "See you Friday.")
        XCTAssertEqual(found, [])
    }

    func testIgnoresWordsKindlingDidNotType() {
        // The user fixed their own earlier typing, not the dictation.
        let found = CorrectionFinder.find(pasted: "sounds good",
                                          before: "Hi Jhon, sounds good",
                                          after: "Hi John, sounds good")
        XCTAssertEqual(found, [])
    }

    func testIgnoresNoChangeAndAddedText() {
        XCTAssertEqual(CorrectionFinder.find(pasted: "hello there", before: "hello there", after: "hello there"), [])
        XCTAssertEqual(CorrectionFinder.find(pasted: "hello there", before: "hello there", after: "hello there friend"), [])
    }

    func testIgnoresWordsAlreadyInTheList() {
        let known = WordList(text: "Erjan -> Arjun")
        XCTAssertEqual(CorrectionFinder.find(pasted: "Erjan", before: "Erjan", after: "Arjun", known: known), [])
    }

    func testIgnoresNumbersAndSymbols() {
        XCTAssertEqual(CorrectionFinder.find(pasted: "at three", before: "at three", after: "at 3"), [])
    }

    func testFindsSeveralFixes() {
        let found = CorrectionFinder.find(pasted: "Erjan and Priya met Kaveri", before: "Erjan and Priya met Kaveri",
                                          after: "Arjun and Priya met Kaveri.")
        XCTAssertEqual(found.map(\.written), ["Arjun"])
        let two = CorrectionFinder.find(pasted: "erjan met kavery", before: "erjan met kavery", after: "Arjun met Kaveri")
        XCTAssertEqual(two.map(\.written), ["Arjun", "Kaveri"])
    }

    func testAddingToTheList() {
        XCTAssertEqual(WordList.adding(.init(heard: "Erjan", written: "Arjun"), to: "Kindling"), "Kindling\nErjan -> Arjun\n")
        XCTAssertEqual(WordList.adding(.init(heard: "kindling", written: "Kindling"), to: ""), "Kindling\n")
        let list = WordList(text: WordList.adding(.init(heard: "Erjan", written: "Arjun"), to: ""))
        XCTAssertEqual(list.apply(to: "Thanks, Erjan."), "Thanks, Arjun.")
    }
}
