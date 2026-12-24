import XCTest
@testable import KindlingCore

/// Take-back commands, said every way people say them, with and without the
/// punctuation the speech model may or may not add for a pause. Each table
/// goes through the exact text path the live box and the pasted text share.
final class SpokenCommandTests: XCTestCase {
    private func box(_ s: String) -> String { TextCleaner.clean(s) }

    static let sentenceCommands = [
        "delete that last sentence", "delete the last sentence", "delete last sentence", "delete that sentence",
        "delete my last sentence", "delete the previous sentence", "delete that whole sentence",
        "delete that last part", "delete the last part", "delete that part", "delete that last bit", "delete that last line",
        "scratch that", "scratch that last sentence", "scratch the last part", "scratch that last part",
        "strike that", "strike that last sentence", "erase that last sentence", "remove that last sentence",
        "erase the last sentence", "undo that last sentence", "take out that last sentence", "get rid of that last sentence",
        "cut that last sentence", "take that last sentence out", "delete that last sentence please", "please delete that last sentence",
        "actually delete that last sentence", "wait delete that last sentence", "no wait scratch that", "wait no scratch that",
        "okay delete that last sentence", "oh delete that last sentence", "sorry delete that last sentence",
        "never mind delete that last sentence", "actually no scratch that", "um delete that last sentence",
        "uh scratch that", "umm okay delete that last part", "no no delete that last sentence",
    ]

    /// Every wording, in every way the speech model might punctuate it.
    func testEveryWordingWithEveryPunctuation() {
        var cases: [(said: String, expected: String)] = []
        for command in Self.sentenceCommands {
            let capital = command.prefix(1).uppercased() + command.dropFirst()
            let before = "Thanks for coming. The budget is due on Monday"
            let after = "The budget is due on Friday."
            let expected = "Thanks for coming. The budget is due on Friday."
            cases.append(("\(before). \(capital). \(after)", expected))            // clear pauses
            cases.append(("\(before), \(command). \(after)", expected))            // short pause
            cases.append(("\(before) \(command). \(after)", expected))             // no pause before
            cases.append(("\(before). \(capital) the budget is due on Friday.", expected)) // no pause after
            cases.append(("\(before) \(command) the budget is due on Friday.", expected))  // no pause at all
            cases.append(("\(before) \(command), the budget is due on Friday.", expected))
            cases.append(("\(before) \(command)", "Thanks for coming."))            // nothing after
            cases.append(("\(before). \(capital).", "Thanks for coming."))
            cases.append(("\(before). Um, \(command). \(after)", expected))        // a filler in the way
            cases.append(("\(before) um \(command) uh the budget is due on Friday.", expected))
        }
        checkAll("commands, every punctuation", cases, box)
    }

    func testBareDeleteThat() {
        checkAll("bare delete that", [
            ("Meet at noon. Delete that. Meet at one.", "Meet at one."),
            ("Thanks for the notes. Meet at noon, delete that. Meet at one.", "Thanks for the notes. Meet at one."),
            ("Thanks for the notes. The demo is at noon delete that the demo is at one.", "Thanks for the notes. The demo is at one."),
            ("Thanks for the notes. The demo is at noon delete that", "Thanks for the notes."),
            ("Thanks for the notes. The demo is at noon erase that. We start at one.", "Thanks for the notes. We start at one."),
            ("Thanks for lunch delete that thanks for dinner.", "Thanks for dinner."),
            ("The demo is at noon delete that my flight lands at one.", "My flight lands at one."),
        ], box)
    }

    /// "delete the last two sentences", "delete that last word", "delete the last three words".
    func testCounts() {
        checkAll("counts", [
            ("We ship Monday. We rest Tuesday. We party Wednesday. Delete the last two sentences. See you soon.",
             "We ship Monday. See you soon."),
            ("We ship Monday. We rest Tuesday. We party Wednesday delete that last sentence", "We ship Monday. We rest Tuesday."),
            ("We ship Monday. We rest Tuesday. Delete the last three sentences. Hello.", "Hello."),
            ("The plan is simple and very cheap. Delete the last three words. It works.", "The plan is simple. It works."),
            ("I'll bring the blue notebook. Delete that last word.", "I'll bring the blue."),
            ("Let's meet at noon delete that last word one", "Let's meet at one"),
            ("Let's meet at noon. Delete that last word. One.", "Let's meet at one."),
            ("Let's meet at noon. Delete the last word. One o'clock works.", "Let's meet at one o'clock works."),
        ], box)
    }

    /// Two take-backs in one go, and take-backs in a row.
    func testSeveralInOneDictation() {
        checkAll("several", [
            ("One is a blog. Scratch that. Two is a newsletter. Delete that last sentence. Let's do a podcast.", "Let's do a podcast."),
            ("We ship Monday. We rest Tuesday. We party Wednesday. Delete that last sentence. Delete that last sentence. Bye.",
             "We ship Monday. Bye."),
            ("We ship Monday. We rest Tuesday delete that last sentence we rest Wednesday delete that last sentence we rest Thursday.",
             "We ship Monday. We rest Thursday."),
        ], box)
    }

    /// "delete that ___": the words you name go, the rest of the sentence stays.
    func testDeleteNamedWords() {
        checkAll("named words", [
            ("I need eggs, milk, and bread. Delete that bread.", "I need eggs and milk."),
            ("I need eggs, milk, and bread, delete that bread.", "I need eggs and milk."),
            ("I need eggs, milk and bread. Delete that bread. See you.", "I need eggs and milk. See you."),
            ("If it rains, bring boots and gloves. Delete that gloves.", "If it rains, bring boots."),
            ("Bring snacks and drinks. Delete that drinks. See you there.", "Bring snacks. See you there."),
            ("I will be really late tonight. Delete the word really.", "I will be late tonight."),
            ("I will be really late tonight delete the word really", "I will be late tonight"),
            ("Let's meet on Thursday at noon, delete that at noon.", "Let's meet on Thursday."),
            ("Let's meet on Thursday at noon. Um, delete that at noon.", "Let's meet on Thursday."),
            ("Let's meet on Thursday at noon. Delete that noon.", "Let's meet on Thursday."),
            ("Bring the charger and the blue umbrella. Delete that part about the umbrella.", "Bring the charger."),
            ("Bring the charger and the blue umbrella. Delete that umbrella part.", "Bring the charger."),
            ("The launch is Friday. Sam is late again. We ship on time. Delete that part about Sam.", "The launch is Friday. We ship on time."),
            ("I will be really late tonight, delete the word really.", "I will be late tonight."),
            ("Bring the charger and the blue umbrella, delete that part about the charger.", "The blue umbrella."),
            ("Groceries new line milk new line eggs new line bread delete that bread", "Groceries\nMilk\nEggs"),
            ("Tell Maya hello. Delete the word hello. Thanks.", "Tell Maya. Thanks."),
        ], box)
    }

    /// The hard half: said as part of a sentence, the same words stay put.
    func testMentionsStay() {
        let stay = [
            "I told my friend to delete that last sentence from his essay before he sent it.",
            "I told my friend to delete that last sentence before he sent it.",
            "So I was using double-tap mode and told it in double-tap mode to delete that last sentence, and it had some problems.",
            "Can you delete that file before Friday?", "Could you delete that last sentence for me?",
            "Can you delete that last sentence?", "Please strike that from the record.",
            "I asked her to scratch that idea. It was a good call.", "We should delete that branch after the merge.",
            "I scratched that car last year.", "He said delete that last part, but I kept it.",
            "The delete that last sentence command is not working properly.",
            "When I say delete that last sentence, it should work.", "When I say, delete that last sentence, it should work.",
            "The scratch that command works.", "Then I had to delete that last part and start over.",
            "There's an old helper function in the utils file. Delete that function and run the tests again.",
            "There's an old helper function in the utils file. Delete that function.",
            "The cache folder is huge. Delete the cache folder.", "Open the file. Delete the file. Then push.",
            "Go to the readme. Delete the last paragraph and add a new one.", "Open settings and delete the last row.",
            "Open the page. Delete the last row.", "Delete that branch after the merge.",
            "Don't delete that last sentence.", "I'll delete that last part later.", "They want us to remove that last sentence.",
            "You can say scratch that or delete that.", "Never delete that last line in the config.",
            "Look at the intro and delete that last sentence.", "Look at the intro, then delete that last sentence.",
            "I already deleted that last sentence.", "He tried deleting that last part.", "Let's delete that last sentence.",
            "I want to take that last part out of the deck.", "Tell him delete that last sentence.",
            "The part about Sam is great.", "What does undo that mean?", "I need to undo that change.",
            "Delete the last sentence of the intro.", "Delete that last sentence from the readme and push.",
            "My favorite part was when we had to scratch that and start over.", "Remove that last item from the list.",
            "Remove that dependency.", "Take that out of the oven.", "Get rid of that old couch.",
        ]
        checkAll("mentions stay", stay.map { ($0, $0) }, box)
    }

    /// Prompts to a coding agent are full of "remove", "delete" and "undo". They stay word for word.
    func testInstructionsToSomeoneElseStay() {
        let stay = [
            "The code logs passwords. Remove that.", "There's a console log in the handler. Please remove that.",
            "Your last commit broke the tests. Undo that please.", "The migration failed. Undo that. Then run it again with the new schema.",
            "Add tests, remove that, and push.", "Open the readme. Delete the last paragraph. Then add a section on setup.",
            "Look at the test file. Remove the last line. Then run the tests.", "Go to the end of the file, delete the last line, and save.",
            "On the homepage delete the last sentence.", "On the homepage, delete that last sentence.",
            "Write a function that trims the string. Remove the last word. Return the rest.", "We no longer need lodash. Remove lodash.",
            "I moved utils into helpers. Delete utils.", "Dark mode is broken. Remove dark mode.",
            "The table shows name, email and phone. Remove phone.", "We have two files, foo and bar. Delete bar.",
            "The landing page mentions free trials. Take out the part about free trials.",
            "The readme talks about pricing and billing. Delete the part about pricing.", "The title says hello world. Delete the word hello.",
            "The repo has old code. Delete that code.", "Go to the intro, delete that last sentence, and save.",
            "Keep the intro, but delete that last sentence.", "The draft looks great but remove that last part.",
            "Undo that last part. Try again with a different color.", "Remove that last part. Make the button blue.",
            "The output looks right. Undo that last part. Keep the rest.", "Remove that last sentence. Make the button blue.",
            "Add a sidebar. Scratch that last idea. Use a modal.", "Add a sidebar. Scratch that approach. Use a modal.",
            "Scratch that code and start over.", "Erase the last two words.",
            "We started from scratch that day.", "We built this from scratch that summer.", "Delete that last sentence never works.",
            "Delete that last sentence doesn't work.", "Scratch that doesn't work.", "Fix delete that last sentence.",
        ]
        checkAll("instructions stay", stay.map { ($0, $0) }, box)
    }

    /// The command goes, and the "send it" after it is still heard as one.
    func testSendItAfterATakeBack() {
        let text = TextCleaner.clean("Thanks for lunch. See you at six delete that last sentence send it")
        let result = TextCleaner.takeSendCommand(text)
        XCTAssertTrue(result.send)
        XCTAssertEqual(result.text, "Thanks for lunch.")
    }

    func testOddInputNeverCrashes() {
        for said in ["", " ", ".", ",", "\n", "...", "- -", "Um. Uh.", "delete", "delete that", "delete the", "take that", "or", "I like tea, or",
                     "Do you want coffee, or.", "We could get pizza, or um", "scratch that scratch that scratch that", "5 actually", "Monday, actually",
                     "\"", "🎉", "delete that last two", "the word", "delete the word", "at five no"] {
            _ = TextCleaner.clean(said)
            _ = TextCleaner.clean(said, thorough: true)
        }
        XCTAssertEqual(TextCleaner.clean("I met Dr. Smith today, delete that last sentence."), "")
        XCTAssertEqual(TextCleaner.clean("Hello Sam, new line, thanks for the notes, scratch that."), "Hello Sam")
    }

    /// A mention and a real command in the same dictation.
    func testMentionThenCommand() {
        checkAll("mention then command", [
            ("I told him to delete that last part. Meet at noon. Scratch that. Meet at one.", "I told him to delete that last part. Meet at one."),
            ("Tell Sam to delete that draft. Meet at noon delete that last sentence meet at one.", "Tell Sam to delete that draft. Meet at one."),
        ], box)
    }

    /// "Monday actually Tuesday": a like-for-like swap, in the box as well as the pasted text.
    func testLikeForLikeSwap() {
        checkAll("like for like", [
            ("let's meet Monday actually Tuesday", "Let's meet Tuesday"),
            ("Let's meet Monday, actually Tuesday.", "Let's meet Tuesday."),
            ("Let's meet Monday, actually, Tuesday.", "Let's meet Tuesday."),
            ("Let's meet Monday. Actually, Tuesday.", "Let's meet Tuesday."),
            ("Let's meet Monday, no wait, Tuesday.", "Let's meet Tuesday."),
            ("Let's meet Monday, um, actually make it Tuesday.", "Let's meet Tuesday."),
            ("Let's meet Monday scratch that Tuesday.", "Let's meet Tuesday."),
            ("Let's meet Monday. Scratch that. Tuesday.", "Let's meet Tuesday."),
            ("Let's meet Monday, I mean Tuesday at noon.", "Let's meet Tuesday at noon."),
            ("Can you send it by Thursday, no wait, by Wednesday, and copy Sam?", "Can you send it by Wednesday, and copy Sam?"),
            ("Let's meet at 2 actually 3.", "Let's meet at 3."), ("Let's meet at two, actually three.", "Let's meet at three."),
            ("Lunch is at 2 PM, sorry, 3 PM.", "Lunch is at 3 PM."), ("It costs $50, no, $60.", "It costs $60."),
            ("See you tomorrow, actually tonight.", "See you tonight."), ("We launch in March, I mean April.", "We launch in April."),
        ], box)
        let stay = ["It actually worked on Monday.", "I met him Monday, and Tuesday was fine.", "Monday or Tuesday works.",
                    "I can do Monday, actually Tuesday works better.",
                    "I called at five, no one answered.", "We invited ten, no one came.", "Dinner is at seven, no two ways about it.",
                    "I'll be there at six, sorry one second.", "Set the padding to 10, make it 20 on mobile.",
                    "For button one, make it two times bigger.", "We are closed Sunday, no Monday meetings either.", "We meet on Monday, Tuesday, and Friday.",
                    "I actually like Tuesday.", "Wait until Friday, then call me.", "No, Tuesday is fine.",
                    "Is it Monday? No, Tuesday is the day.", "I have one, no more.", "Call me at 5, sorry for the late notice."]
        checkAll("like for like, left alone", stay.map { ($0, $0) }, box)
    }

    /// What's pasted starts from the same text the box shows.
    func testPastedTextStartsFromTheBox() {
        for command in Self.sentenceCommands {
            let said = "Thanks for coming. The budget is due on Monday \(command) the budget is due on Friday."
            XCTAssertEqual(TextCleaner.clean(said, thorough: true), "Thanks for coming. The budget is due on Friday.", command)
        }
    }
}
