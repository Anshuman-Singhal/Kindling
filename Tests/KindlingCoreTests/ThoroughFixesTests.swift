import XCTest
@testable import KindlingCore

/// Plain rules for what Apple's small model can't untangle: "X, or Y actually",
/// "where just where" and an opening "And so".
final class ThoroughFixesTests: XCTestCase {
    func testOneWordSwap() {
        XCTAssertEqual(TextCleaner.thoroughFixes("what the council found and decided, or proposed actually, I should do."),
                       "what the council found and proposed I should do.")
    }

    func testPhraseSwapStartsAtTheMatchingWord() {
        XCTAssertEqual(TextCleaner.thoroughFixes("The issue is that the login page, or the signup page actually, is slow."),
                       "The issue is that the signup page is slow.")
        XCTAssertEqual(TextCleaner.thoroughFixes("We went to Paris, or Rome actually."), "We went to Rome.")
    }

    func testPlainOrIsLeftAlone() {
        for said in ["Do you want Monday, or Tuesday?", "I liked it, or at least I think so.",
                     "I actually liked it, or most of it."] {
            XCTAssertEqual(TextCleaner.thoroughFixes(said), said)
        }
    }

    func testSwapStaysInsideItsSentence() {
        XCTAssertEqual(TextCleaner.clean("Hi. Red, or blue actually, works.", thorough: true), "Hi. Blue works.")
    }

    func testRepeatAroundJust() {
        XCTAssertEqual(TextCleaner.thoroughFixes("So, where just where are we right now?"), "So, where are we right now?")
        XCTAssertEqual(TextCleaner.thoroughFixes("I just like it"), "I just like it")
    }

    func testOpeningAndSo() {
        XCTAssertEqual(TextCleaner.thoroughFixes("We met. And so I did some of that."), "We met. I did some of that.")
        XCTAssertEqual(TextCleaner.thoroughFixes("and so on and so forth"), "and so on and so forth")
        XCTAssertEqual(TextCleaner.thoroughFixes("We met and so we agreed."), "We met and so we agreed.")
    }

    func testThoroughRulesCleanTheSample() {
        let out = TextCleaner.clean(CleanupSamples.thorough[0].said, thorough: true)
        XCTAssertTrue(out.contains("found and discovered and proposed I should do."), out)
        XCTAssertTrue(out.contains(" I did some of that."), out)
        XCTAssertTrue(out.hasSuffix(" Where are we right now?"), out)
        XCTAssertTrue(TextCleaner.clean(CleanupSamples.thorough[3].said, thorough: true)
            .contains("the signup page is loading"))
    }

    func testLightRulesKeepTheWording() {
        XCTAssertTrue(TextCleaner.clean(CleanupSamples.thorough[0].said, thorough: false).contains("or proposed actually"))
    }

    func testSafetyCheckTakesTheFixedText() {
        for sample in CleanupSamples.thorough {
            let fixed = TextCleaner.thoroughFixes(sample.said)
            XCTAssertTrue(SmartCleanup.accept(input: fixed, output: sample.expected, thorough: true), sample.name)
        }
    }
}
