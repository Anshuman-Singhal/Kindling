import XCTest
@testable import KindlingCore

/// Thorough's sentence pass: rambling speech comes out as proper sentences by rules alone,
/// so it holds up even when Apple's model hands the text back unchanged.
final class SentenceTests: XCTestCase {
    private func thorough(_ s: String) -> String { TextCleaner.clean(s, thorough: true) }

    func testRamblingBecomesSentences() {
        checkAll("rambling", [
            ("Hey Priya, thanks for the notes, I went through the deck last night, it looks great, I just have two small comments, the first slide is too busy and the chart on slide five is missing a label.",
             "Hey Priya, thanks for the notes. I went through the deck last night. It looks great. I just have two small comments. The first slide is too busy and the chart on slide five is missing a label."),
            ("So um yeah basically I was thinking we could uh we could start with the landing page and then we can move on to the dashboard, and I think the main thing is that the login flow is broken right now.",
             "I was thinking we could start with the landing page. Then we can move on to the dashboard, and I think the main thing is that the login flow is broken right now."),
            ("I want to I want to move the launch to next week because the API isn't ready and the design team is still waiting on feedback and I don't think we should rush it.",
             "I want to move the launch to next week because the API isn't ready. The design team is still waiting on feedback and I don't think we should rush it."),
            ("When I got home I realized I left my charger at the office and I had to go back and by the time I got there the building was closed so I just went home and ordered a new one.",
             "When I got home I realized I left my charger at the office. I had to go back and by the time I got there the building was closed. So I just went home and ordered a new one."),
            ("Thanks for the notes, the budget is due on Monday, I will see you all next week.",
             "Thanks for the notes. The budget is due on Monday. I will see you all next week."),
            ("Can you take a look at the pull request. I think there is a bug in the parser",
             "Can you take a look at the pull request? I think there is a bug in the parser."),
            ("You know, the thing is we need more time.", "The thing is we need more time."),
            ("I'm tired but you know we should probably ask her.", "I'm tired but we should probably ask her."),
            ("We were like really tired after the trip.", "We were really tired after the trip."),
            ("Uh. Okay so um. Let's start.", "Let's start."),
        ], thorough)
    }

    /// Sentences that are fine stay exactly as they are.
    func testGoodSentencesStay() {
        let stay = [
            "If you are free tomorrow and we can get a room, let's meet at noon.", "If it rains, we'll stay inside.",
            "On Monday, we ship the update.", "It's good, I think, but we should test it.", "It's good, I think.",
            "My sister, the one you met, is coming to dinner.", "He said, we need more time.", "As I said, the plan is fine.",
            "I came, I saw, I conquered.", "The good news is, we won.", "What I want is, we ship on time.",
            "The book that Sam and I wrote about the history of the city and its people and the river that runs through it is finally coming out in the spring.",
            "I told him that if the build fails and we can't fix it by Friday then we need to push the release to the following week and let the client know as soon as possible about it.",
            "We went to the store and bought eggs and milk and bread and butter and cheese and then came home and cooked dinner for everyone in the house.",
            "On Monday we finish the design review, on Tuesday the engineers start on the search page, and on Wednesday we ship.",
            "So far it works.", "So much for that plan.", "Like I said, it works.", "Well done, team.", "Okay. Let's start.",
            "It goes over and over and over.", "Should you need help, call me.", "The meeting's at noon, bring your laptop, and don't forget the charger.",
            "Do you know the answer?", "Do it in a separate branch.", "Have it return an error when the input is empty.",
            "Based on the data, we should wait.", "According to Sam, the launch is fine.", "Thanks to Sam, the launch went well.",
            "Assuming it works, we can ship.", "Looking at the logs, the error is clear.", "The last time we met, you said yes.",
            "Not only is it slow, it is also loud.", "Had I known, I would have called.", "So that we are clear, the plan is fine.",
            "First, we need flour, then, we need eggs.", "The code is one two one two three four.", "Call 415 867 415 867.", "Milk\nEggs\nBread and butter and jam too", "Can you fix this, it keeps crashing.",
            "Please check why the page with the images and the videos are still loading way too slowly for me and for everyone else on the team today.",
            "The thing I noticed is that the app and the website are different colors even though we agreed on one palette for both of them last week.", "Run ./build and check .env first.", "Open README.md. Then check it.",
        ]
        checkAll("good sentences stay", stay.map { ($0, $0) }, thorough)
    }

    func testCleaningTwiceChangesNothing() {
        let texts = CleanupSamples.thorough.map(\.said) + [
            "Hey Priya, thanks for the notes, I went through the deck last night, it looks great, I just have two small comments.",
            "Thanks for coming. The budget is due on Monday delete that last sentence the budget is due on Friday.",
        ]
        for text in texts {
            let once = thorough(text)
            XCTAssertEqual(thorough(once), once)
        }
    }

    /// Whatever the model answers, no um gets pasted and its formatting survives.
    func testFinishKeepsTheModelsFormatting() {
        let list = "Bring:\n1. Eggs\n2. Milk\n\n- $5,000\n- 3:30 PM"
        XCTAssertEqual(TextCleaner.finish(list), list)
        XCTAssertEqual(TextCleaner.finish("So, um, the the plan is fine."), "So the plan is fine.")
    }

    func testLightKeepsTheWordingAndSentences() {
        let said = "Hey Priya, thanks for the notes, I went through the deck last night, it looks great."
        XCTAssertEqual(TextCleaner.clean(said), said)
    }

    /// The live box cleans the whole dictation again on every refresh.
    func testLongDictationStaysFast() {
        let long = String(repeating: "We could, uh, move the launch to Monday and I think the team is ready, the budget is due then. ", count: 100)
        let start = Date()
        _ = TextCleaner.clean(long)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1)
    }
}
