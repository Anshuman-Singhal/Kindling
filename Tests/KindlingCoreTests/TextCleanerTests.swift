import XCTest
@testable import KindlingCore

/// Saved before-and-after examples. Each one must come out exactly as written.
final class TextCleanerTests: XCTestCase {
    private func check(_ raw: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(TextCleaner.clean(raw), expected, file: file, line: line)
    }

    func testRemovesFillers() {
        check("Um, I think we should, uh, ship it on Friday.", "I think we should ship it on Friday.")
        // A filler between two commas takes both commas with it (so "should, uh, ship" reads cleanly).
        check("So, um, yeah.", "So yeah.")
        check("Hmm. Let me think about it.", "Let me think about it.")
    }

    func testLeavesNormalWordsAlone() {
        check("The umbrella is in the hall.", "The umbrella is in the hall.")
        check("Errands are done, ahead of schedule.", "Errands are done, ahead of schedule.")
    }

    func testCollapsesStutters() {
        check("I I think the the plan works.", "I think the plan works.")
        check("He had had enough.", "He had had enough.")
    }

    func testScratchThatDropsTheSentenceBefore() {
        check("Send it Monday. Actually scratch that, send it Tuesday.", "Send it Tuesday.")
        check("Meet at noon. Scratch that. Meet at one.", "Meet at one.")
    }

    func testDeleteThatLastPart() {
        check("Thanks for the notes. I loved the intro. Wait, delete that last part. See you soon.",
              "Thanks for the notes. See you soon.")
        check("Call me at six. Scratch that last part. Call me at seven.", "Call me at seven.")
        // Said fluently inside a sentence, it's just words.
        check("I asked it to delete that last part and it worked.", "I asked it to delete that last part and it worked.")
    }

    func testDeleteThatLastSentence() {
        check("I'll be there at five. Delete that last sentence. See you soon.", "See you soon.")
        check("Lunch is on me. The menu looks great. Scratch that last sentence, see you at noon.",
              "Lunch is on me. See you at noon.")
        check("Bring the charger. Delete the last sentence.", "")
    }

    /// Said fluently inside a sentence, a take-back phrase is just words. (The
    /// double-tap preview used to cut this back to "Last sentence, and it had some problems.")
    func testTakeBackInsideASentenceStays() {
        check("So I was using double-tap mode and told it in double-tap mode to delete that last sentence, and it had some problems.",
              "So I was using double-tap mode and told it in double-tap mode to delete that last sentence, and it had some problems.")
        check("Can you delete that file before Friday?", "Can you delete that file before Friday?")
        check("I asked her to scratch that idea. It was a good call.", "I asked her to scratch that idea. It was a good call.")
        check("Please strike that from the record.", "Please strike that from the record.")
    }

    /// A real take-back later in the same dictation still works after a fluent one.
    func testFluentThenRealTakeBack() {
        check("Tell Sam to delete that draft. Meet at noon. Scratch that. Meet at one.",
              "Tell Sam to delete that draft. Meet at one.")
    }

    /// The double-tap preview re-cleans the whole transcript every second, so a
    /// take-back drops the sentence from the text box as soon as it's heard, and
    /// what you say next carries on from there.
    func testPreviewDropsSentenceLiveAndCarriesOn() {
        let ticks = [
            ("Meet at five.", "Meet at five."),
            ("Meet at five. Delete that last sentence", ""),
            ("Meet at five. Delete that last sentence.", ""),
            ("Meet at five. Delete that last sentence. Meet at six", "Meet at six"),
            ("Meet at five. Delete that last sentence. Meet at six. Bring snacks.", "Meet at six. Bring snacks."),
            ("Meet at five. Delete that last sentence. Meet at six. Bring snacks. Scratch that last part. Bring drinks",
             "Meet at six. Bring drinks"),
        ]
        for (heard, shown) in ticks { check(heard, shown) }
    }

    /// What Smart Cleanup is given: the take-backs already applied, the same way the
    /// text box applies them. His three checks from Dec 22, 2026, as transcribed.
    func testTakeBacksAppliedBeforeTheModel() {
        XCTAssertEqual(TextCleaner.applyTakeBacks(
            "I told my friend to delete that last sentence from his essay before he sent it."),
            "I told my friend to delete that last sentence from his essay before he sent it.")
        XCTAssertEqual(TextCleaner.applyTakeBacks(
            "The meeting is on Thursday at noon. Delete that last sentence. The meeting moved to Friday."),
            "The meeting moved to Friday.")
        XCTAssertEqual(TextCleaner.applyTakeBacks(
            "The meeting's on Thursday at noon. Delete that last sentence. The meeting moved to Friday."),
            "The meeting moved to Friday.")
        XCTAssertEqual(TextCleaner.applyTakeBacks(
            "First idea is a blog. Scratch that last part. First idea is a newsletter. Delete that last sentence. Let's go with a podcast."),
            "Let's go with a podcast.")
        // Nothing left to clean: the app pastes the rules' empty text.
        XCTAssertEqual(TextCleaner.applyTakeBacks("Bring the charger. Delete that last sentence."), "")
    }

    /// The rules-only final text (Light, or no Apple model) matches too, in Thorough as well.
    func testFinalTextMatchesTheBoxWithoutTheModel() {
        let said = "The meeting is on Thursday at noon. Delete that last sentence. The meeting moved to Friday."
        XCTAssertEqual(TextCleaner.clean(said), "The meeting moved to Friday.")
        XCTAssertEqual(TextCleaner.clean(said, thorough: true), "The meeting moved to Friday.")
        let three = "First idea is a blog. Scratch that last part. First idea is a newsletter. Delete that last sentence. Let's go with a podcast."
        XCTAssertEqual(TextCleaner.clean(three, thorough: true), "Let's go with a podcast.")
    }

    /// A quick take-back between commas swaps just the words before it; it never drops
    /// the whole sentence. Same in the box (Light rules), Thorough rules and the model's input.
    func testInlineTakeBackSwapsJustTheWords() {
        let cases = [
            ("Let's meet Monday, scratch that, Tuesday.", "Let's meet Tuesday."),
            ("let's meet Monday, actually scratch that, Tuesday", "Let's meet Tuesday"),
            ("Let's meet Monday, scratch that, let's meet Tuesday.", "Let's meet Tuesday."),
            ("Tell the team the launch is on Monday, scratch that, the launch is Tuesday.",
             "Tell the team the launch is Tuesday."),
            ("I'll bring chips, delete that, cookies. See you there.", "I'll bring cookies. See you there."),
        ]
        for (said, expected) in cases {
            XCTAssertEqual(TextCleaner.clean(said), expected)
            XCTAssertEqual(TextCleaner.clean(said, thorough: true), expected)
            XCTAssertEqual(TextCleaner.applyTakeBacks(said), expected)
        }
    }

    /// When it's unclear what the new words replace, the sentence before is dropped as before.
    func testInlineTakeBackFallsBackToTheSentence() {
        check("Let's meet Monday, scratch that, how about we just skip the meeting entirely this week.",
              "How about we just skip the meeting entirely this week.")
    }

    func testUndoAtTheStartJustDisappears() {
        check("Scratch that. Hello there.", "Hello there.")
    }

    func testNewLineAndParagraph() {
        check("Hi Sam, new paragraph, thanks for the update. New line. Talk soon.",
              "Hi Sam\n\nThanks for the update.\nTalk soon.")
    }

    func testCapitalizesAfterEdits() {
        check("uh, okay. um, sounds good.", "Okay. Sounds good.")
    }

    func testEmptyAndFillerOnly() {
        check("", "")
        check("Um.", "")
    }
}
