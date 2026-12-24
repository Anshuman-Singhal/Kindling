import XCTest
@testable import KindlingCore

/// Ums and ahs always go, however they're spelled, and never take a real word
/// or the end of a sentence with them.
final class FillerTests: XCTestCase {
    static let spellings = ["um", "umm", "ummm", "ummmm", "uh", "uhh", "uhhh", "uhhhh", "uhm", "uhmm", "ah", "ahh", "ahhh", "aah",
                            "er", "erm", "errm", "hmm", "hm", "hmmm", "mm", "mmm", "mhm", "mm-hmm", "mmhmm", "uh-huh", "eh", "ehh", "aha", "ah-ha"]

    func testEverySpellingInEveryPlace() {
        var cases: [(said: String, expected: String)] = []
        for f in Self.spellings {
            let cap = f.prefix(1).uppercased() + f.dropFirst()
            cases += [
                ("\(cap), we ship on Friday.", "We ship on Friday."), ("\(cap) we ship on Friday.", "We ship on Friday."),
                ("\(cap). We ship on Friday.", "We ship on Friday."), ("\(cap)... we ship on Friday.", "We ship on Friday."),
                ("We ship, \(f), on Friday.", "We ship on Friday."), ("We ship \(f) on Friday.", "We ship on Friday."),
                ("We ship \(f), on Friday.", "We ship on Friday."), ("We ship \(f)- on Friday.", "We ship on Friday."),
                ("We ship on Friday, \(f).", "We ship on Friday."), ("We ship on Friday \(f).", "We ship on Friday."),
                ("We ship on Friday. \(cap). See you there.", "We ship on Friday. See you there."),
                ("We ship on Friday, \(f), \(f), see you there.", "We ship on Friday see you there."),
                ("Do we ship on Friday, \(f)?", "Do we ship on Friday?"),
                ("We ship on Friday \(f)", "We ship on Friday"),
            ]
        }
        checkAll("fillers, every spelling and place", cases) { TextCleaner.clean($0) }
    }

    func testRealWordsStay() {
        let stay = ["The ER is open.", "It's 5 mm wide.", "The umbrella is in the hall.", "Uh-oh, it broke.", "Oh, that's fine.",
                    "Ahmed and Erin are here.", "He's in the ERM team.", "It was an aha moment.", "Hers is the red one.", "Huh, interesting.", "He said \"um\" a lot.",
                    "Let's err on the side of caution.", "We picked plan A. Then we shipped."]
        checkAll("real words stay", stay.map { ($0, $0) }) { TextCleaner.clean($0) }
    }

    /// A pause around an um can make the speech model end the sentence too early.
    func testPauseDoesNotBreakTheSentence() {
        checkAll("no false breaks", [
            ("The budget is. Um. About five hundred.", "The budget is about five hundred."),
            ("The budget is, um. About five hundred.", "The budget is about five hundred."),
            ("I want to. Uh, move the launch.", "I want to move the launch."),
            ("We need the. New file.", "We need the new file."),
            ("It's for Sam and. Um, Priya.", "It's for Sam and Priya."),
            ("I went home. Um, then I slept.", "I went home. Then I slept."),
            ("That's where we are. Um, now let's talk about pricing.", "That's where we are. Now let's talk about pricing."),
            ("I don't know what it is. Um, let's check.", "I don't know what it is. Let's check."),
            ("Yes we will. Uh, Sam will help.", "Yes we will. Sam will help."),
            ("Log in. Um, click settings. Then log out.", "Log in. Click settings. Then log out."),
            ("Turn it on. Uh, check the logs.", "Turn it on. Check the logs."),
            ("Log in. Um, then click settings.", "Log in. Then click settings."),
        ]) { TextCleaner.clean($0) }
    }

    func testStuttersAroundFillers() {
        checkAll("stutters", [
            ("I, I think the, um, the plan works.", "I think the plan works."),
            ("We need to, uh, to move it.", "We need to move it."),
            ("The uh the uh the API isn't ready.", "The API isn't ready."),
            ("No, no, that's fine.", "No, no, that's fine."),
            ("It's very, very good.", "It's very, very good."),
        ]) { TextCleaner.clean($0) }
    }
}
