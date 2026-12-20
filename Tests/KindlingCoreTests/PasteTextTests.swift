import XCTest
@testable import KindlingCore

final class PasteTextTests: XCTestCase {
    func testAddsSpaceAfterFinishedSentence() {
        XCTAssertEqual(PasteText.prepare("All done."), "All done. ")
        XCTAssertEqual(PasteText.prepare("Really?"), "Really? ")
    }

    func testLeavesUnfinishedTextAlone() {
        XCTAssertEqual(PasteText.prepare("hello"), "hello")
        XCTAssertEqual(PasteText.prepare(""), "")
    }

    func testRestoresClipboardOnlyIfUntouched() {
        XCTAssertTrue(PasteText.shouldRestoreClipboard(changeCountAfterOurWrite: 5, changeCountNow: 5))
        XCTAssertFalse(PasteText.shouldRestoreClipboard(changeCountAfterOurWrite: 5, changeCountNow: 6))
    }
}
