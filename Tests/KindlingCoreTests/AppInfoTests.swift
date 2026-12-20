import XCTest
@testable import KindlingCore

final class AppInfoTests: XCTestCase {
    func testNamesAreSet() {
        XCTAssertEqual(AppInfo.name, "Kindling")
        XCTAssertEqual(AppInfo.petName, "Ember")
    }

    func testEveryStateHasAMenuTitle() {
        for state in [EmberState.preparing, .idle, .listening, .transcribing] {
            XCTAssertFalse(state.menuTitle.isEmpty)
        }
    }
}
