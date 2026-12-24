import XCTest
@testable import KindlingCore

/// Word for word what the speech model wrote when these lines were spoken on a Mac (Dec 24, 2026),
/// odd commas and all. These are the shapes the rules really get.
final class HeardTranscriptTests: XCTestCase {
    func testCommands() {
        checkAll("heard commands", [
            // At a normal pace two sentences come joined by a comma. Only the last one goes.
            ("Thanks for the notes, the budget is due on Monday, delete that last sentence.", "Thanks for the notes."),
            ("Thanks for the notes, the budget is due on Monday, delete that last sentence, I will see you all next week.",
             "Thanks for the notes. I will see you all next week."),
            ("Thanks for the notes, the budget is due on Monday, um delete that last sentence.", "Thanks for the notes."),
            ("Thanks for the notes, the budget is due on Monday, okay delete that last sentence, I will see you all next week.",
             "Thanks for the notes. I will see you all next week."),
            ("The meeting is on Thursday at noon scratch. That the meeting moved to Friday.", "The meeting moved to Friday."),
            ("The meeting is on Thursday at noon strike that the meeting moved to Friday.", "The meeting moved to Friday."),
            ("The meeting is on Thursday at noon. Wait, no scratch that the meeting moved to Friday.", "The meeting moved to Friday."),
            ("The meeting is on Thursday at noon. Okay, delete that last sentence. The meeting moved to Friday.", "The meeting moved to Friday."),
            ("The meeting is on Thursday at noon um delete that last sentence the meeting moved to Friday.", "The meeting moved to Friday."),
            ("First we ship, then we rest, then we party, delete the last two sentences", "First we ship."),
            ("I need eggs, milk and bread. Delete that bread.", "I need eggs and milk."),
            ("I finished the slides for the deck, my flight lands at 6 on Sunday, delete that last sentence, my flight lands at 8 on Sunday.",
             "I finished the slides for the deck. My flight lands at 8 on Sunday."),
            // "Uh, delete…" heard as "I delete…".
            ("We had a good call with the client, they want to launch in the spring, I delete that last sentence, they want to launch in the fall.",
             "We had a good call with the client. They want to launch in the fall."),
        ]) { TextCleaner.clean($0) }
    }

    func testFillersAndSwaps() {
        checkAll("heard fillers and swaps", [
            ("We could, UH, move the launch, um, to next week.", "We could move the launch to next week."),
            ("MMM, that works for me.", "That works for me."), ("Aha, I agree with you.", "I agree with you."),
            ("The team uh um wants to uh go.", "The team wants to go."), ("Let's meet at 2 actually 3.", "Let's meet at 3."),
            ("Send it by Thursday no wait by Wednesday and copy Sam on it.", "Send it by Wednesday and copy Sam on it."),
        ]) { TextCleaner.clean($0) }
    }

    func testMentions() {
        let stay = ["There is an old helper function in the utils file, delete that function and run the tests again.",
                    "Go to the README, delete the last paragraph and add a new one.", "When I say delete that last sentence it should work.",
                    "Every time I delete that last sentence it crashes.", "Thanks for the feedback. I'll delete that last sentence.",
                    "I was using double tap mode and told it to delete that last sentence and it had some problems."]
        checkAll("heard mentions", stay.map { ($0, $0) }) { TextCleaner.clean($0) }
    }
}
