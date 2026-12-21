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
        XCTAssertEqual(AppContext.chat.adapt("See you at seven. Bring snacks."), "See you at seven. Bring snacks")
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

final class ReviewFixTests: XCTestCase {
    func testSendItMustBeSaidOnItsOwn() {
        XCTAssertTrue(TextCleaner.takeSendCommand("Sounds good. Send it.").send)
        XCTAssertTrue(TextCleaner.takeSendCommand("On my way, send it").send)
        XCTAssertFalse(TextCleaner.takeSendCommand("Finish the report and I'll send it.").send)
        XCTAssertFalse(TextCleaner.takeSendCommand("I told him to press enter").send)
    }

    func testThoroughRulesTakeOutOnlySafeFillerPhrases() {
        XCTAssertEqual(TextCleaner.clean("Yeah, I think it works, you know, pretty well.", thorough: true),
                       "I think it works, pretty well.")
        XCTAssertEqual(TextCleaner.clean("What kind of car do you like?", thorough: true), "What kind of car do you like?")
        XCTAssertEqual(TextCleaner.clean("Yeah, I think it works.", thorough: false), "Yeah, I think it works.")
    }

    func testThoroughLetsTheModelDropFillerPhrases() {
        let said = "yeah so I kind of think we should basically ship it on friday"
        let out = "I think we should ship it on Friday."
        XCTAssertFalse(SmartCleanup.accept(input: said, output: out))
        XCTAssertTrue(SmartCleanup.accept(input: said, output: out, thorough: true))
        XCTAssertTrue(SmartCleanup.needsModel("we should ship it", thorough: true))
        XCTAssertTrue(SmartCleanup.instructions(style: "", thorough: true).contains("kind of"))
    }

    func testFullScreenBelowTheNotch() {
        let w = FullScreen.Window(ownerPID: 1, layer: 0, bounds: CGRect(x: 0, y: 32, width: 1470, height: 924))
        XCTAssertFalse(FullScreen.isFullScreen(windows: [w], frontPID: 1, screen: CGSize(width: 1470, height: 956)))
        XCTAssertTrue(FullScreen.isFullScreen(windows: [w], frontPID: 1, screen: CGSize(width: 1470, height: 956), topInset: 32))
    }

    /// A long hands-free (double-tap) message in a chat app ends like a short one.
    func testLongChatMessageHasNoClosingPeriod() {
        let long = "So the plan for Saturday is a picnic by the lake. Everyone brings one snack. Let me know if you need a ride."
        XCTAssertEqual(AppContext.chat.adapt(long), String(long.dropLast()))
        XCTAssertEqual(AppContext.chat.adapt("Wait for me... I'm close."), "Wait for me... I'm close")
        XCTAssertEqual(AppContext.chat.adapt("Can you make it? Let me know!"), "Can you make it? Let me know!")
    }
}
