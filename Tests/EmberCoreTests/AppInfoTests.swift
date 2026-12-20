import XCTest
@testable import EmberCore

final class AppInfoTests: XCTestCase {
    func testNameIsEmber() {
        XCTAssertEqual(AppInfo.name, "Ember")
    }

    func testEveryStateHasAMenuTitle() {
        for state in [EmberState.idle, .listening, .transcribing] {
            XCTAssertFalse(state.menuTitle.isEmpty)
        }
    }
}
