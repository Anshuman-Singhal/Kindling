import XCTest
@testable import KindlingCore

final class AppContextTests: XCTestCase {
    func testKinds() {
        XCTAssertEqual(AppContext.kind(bundleID: "com.apple.Terminal"), .terminal)
        XCTAssertEqual(AppContext.kind(bundleID: "com.microsoft.VSCode"), .code)
        XCTAssertEqual(AppContext.kind(bundleID: "com.jetbrains.intellij"), .code)
        XCTAssertEqual(AppContext.kind(bundleID: "com.apple.MobileSMS"), .chat)
        XCTAssertEqual(AppContext.kind(bundleID: "com.apple.mail"), .other)
        XCTAssertEqual(AppContext.kind(bundleID: nil), .other)
    }

    func testTerminalReadsLikeACommand() {
        XCTAssertEqual(AppContext.terminal.adapt("Git status."), "git status")
        XCTAssertEqual(AppContext.terminal.adapt("API keys list."), "API keys list")
    }

    func testChatDropsThePeriodOnOneSentence() {
        XCTAssertEqual(AppContext.chat.adapt("See you at seven."), "See you at seven")
        XCTAssertEqual(AppContext.chat.adapt("See you at seven. Bring snacks."), "See you at seven. Bring snacks.")
        XCTAssertEqual(AppContext.chat.adapt("Are you coming?"), "Are you coming?")
    }

    func testCodeOnlyTouchesShortPhrases() {
        XCTAssertEqual(AppContext.code.adapt("User profile view."), "User profile view")
        let long = "This function loads the settings from disk and falls back to defaults."
        XCTAssertEqual(AppContext.code.adapt(long), long)
    }

    func testOtherAppsAndMultiLineAreUntouched() {
        XCTAssertEqual(AppContext.other.adapt("Hello there."), "Hello there.")
        XCTAssertEqual(AppContext.chat.adapt("Line one.\nLine two."), "Line one.\nLine two.")
    }
}
