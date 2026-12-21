import XCTest
@testable import KindlingCore

final class ScreenWordsTests: XCTestCase {
    // MARK: Fixing what was heard

    func testJoinsSpokenWordsIntoACodeWordOnScreen() {
        XCTAssertEqual(ScreenWords.apply(to: "call fetch user prefs here", terms: ["fetchUserPrefs"]),
                       "call fetchUserPrefs here")
    }

    func testFixesANameThatSoundsTheSame() {
        XCTAssertEqual(ScreenWords.apply(to: "Erjan agreed", terms: ["Arjun"]), "Arjun agreed")
        XCTAssertEqual(ScreenWords.apply(to: "Ask Erjan's team.", terms: ["Arjun"]), "Ask Arjun's team.")
    }

    func testNeverChangesEverydayWords() {
        XCTAssertEqual(ScreenWords.apply(to: "over there", terms: ["Thera"]), "over there")
    }

    func testLeavesItWhenTwoScreenWordsSoundAlike() {
        XCTAssertEqual(ScreenWords.apply(to: "Katelyn said yes", terms: ["Kaitlyn", "Caitlin"]), "Katelyn said yes")
        XCTAssertEqual(ScreenWords.apply(to: "Katelyn said yes", terms: ["Kaitlyn"]), "Kaitlyn said yes")
    }

    func testPersonalWordsWin() {
        let words = WordList(text: "cooper net -> Kubernetes")
        let protected = Set(words.entries.flatMap { $0.heard.lowercased().split(separator: " ").map(String.init) })
        let fixed = ScreenWords.apply(to: "deploy to cooper net", terms: ["Coopernet"], protected: protected)
        XCTAssertEqual(words.apply(to: fixed), "deploy to Kubernetes")
    }

    func testTwoEverydayWordsDontBecomeOneCodeWord() {
        // "set up" and "user id" are normal speech even when setUp and userId are on screen.
        XCTAssertEqual(ScreenWords.apply(to: "set up the user id", terms: ["setUp", "userId"]), "set up the user id")
    }

    func testFixesCapitalsAndKeepsPunctuation() {
        XCTAssertEqual(ScreenWords.apply(to: "Push it to github, then tell kalshi.", terms: ["GitHub", "Kalshi"]),
                       "Push it to GitHub, then tell Kalshi.")
    }

    func testDoesNotJoinAcrossPunctuation() {
        XCTAssertEqual(ScreenWords.apply(to: "fetch, user prefs", terms: ["fetchUserPrefs"]), "fetch, user prefs")
    }

    func testShortWordsAndNumbersStay() {
        XCTAssertEqual(ScreenWords.apply(to: "ask Bob at 3", terms: ["Rob", "3D"]), "ask Bob at 3")
    }

    func testNothingOnScreenChangesNothing() {
        XCTAssertEqual(ScreenWords.apply(to: "hello Erjan", terms: []), "hello Erjan")
    }

    // MARK: Collecting words from the screen

    func testHarvestsNamesCodeWordsAndAcronyms() {
        let terms = ScreenWords.harvest("Reply to Arjun about the fetchUserPrefs bug in AppDelegate.swift, cc @maya_k and send the SOW today.")
        XCTAssertEqual(Set(terms), ["Arjun", "fetchUserPrefs", "AppDelegate", "maya_k", "SOW"])
    }

    func testHarvestSkipsLinksKeysAndEverydayWords() {
        XCTAssertEqual(ScreenWords.harvest("The plan. Use sk9fA83kLq0ZpX7mN2vB4 at https://x.io/a now"), [])
        XCTAssertEqual(ScreenWords.harvest("write to Priya.Shah@example.com"), [])
    }

    func testHarvestRanksRepeatedWordsFirst() {
        let terms = ScreenWords.harvest("Kalshi met Priya. Then Priya wrote to Priya's lawyer.")
        XCTAssertEqual(terms.first, "Priya")
        XCTAssertTrue(terms.contains("Kalshi"))
    }

    func testHarvestIsCapped() {
        let text = (0..<500).map { "Name\(String(UnicodeScalar(65 + $0 % 26)!))x\($0 / 26)" }.joined(separator: " ")
        XCTAssertLessThanOrEqual(ScreenWords.harvest(text).count, ScreenWords.maxTerms)
    }

    func testPasswordManagersAreNeverRead() {
        XCTAssertTrue(ScreenWords.skips(bundleID: "com.1password.1password"))
        XCTAssertTrue(ScreenWords.skips(bundleID: "com.apple.Passwords"))
        XCTAssertFalse(ScreenWords.skips(bundleID: "com.tinyspeck.slackmacgap"))
        XCTAssertFalse(ScreenWords.skips(bundleID: nil))
    }

    func testSoundKey() {
        XCTAssertEqual(ScreenWords.phonetic("erjan"), ScreenWords.phonetic("arjun"))
        XCTAssertEqual(ScreenWords.phonetic("kaitlyn"), ScreenWords.phonetic("caitlin"))
        XCTAssertNotEqual(ScreenWords.phonetic("arjun"), ScreenWords.phonetic("archer"))
    }
}

final class HotkeyChordTests: XCTestCase {
    func testMacKeyboardChord() {
        XCTAssertTrue(HotkeyChord.mac.isDown(fn: true, leftControl: true, leftCommand: false))
        XCTAssertFalse(HotkeyChord.mac.isDown(fn: false, leftControl: true, leftCommand: true))
    }

    func testWindowsKeyboardChord() {
        // On a Windows keyboard the bottom-left Ctrl and Windows keys arrive as left Control + left Command.
        XCTAssertTrue(HotkeyChord.windows.isDown(fn: false, leftControl: true, leftCommand: true))
        XCTAssertFalse(HotkeyChord.windows.isDown(fn: true, leftControl: true, leftCommand: false))
    }

    func testEitherIsTheDefault() {
        XCTAssertEqual(HotkeyChord(stored: nil), .either)
        XCTAssertEqual(HotkeyChord(stored: "nonsense"), .either)
        XCTAssertEqual(HotkeyChord(stored: "windows"), .windows)
        XCTAssertTrue(HotkeyChord.either.isDown(fn: true, leftControl: true, leftCommand: false))
        XCTAssertTrue(HotkeyChord.either.isDown(fn: false, leftControl: true, leftCommand: true))
        XCTAssertFalse(HotkeyChord.either.isDown(fn: true, leftControl: false, leftCommand: true))
    }
}
