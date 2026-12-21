import XCTest
@testable import KindlingCore

/// Thorough keeps your words but fixes verbal slips; Light keeps your exact wording.
final class ThoroughCleanupTests: XCTestCase {
    func testThoroughAsksTheModelToFixSlips() {
        let thorough = SmartCleanup.instructions(style: "", thorough: true)
        XCTAssertTrue(thorough.contains("verbal slips"))
        XCTAssertTrue(thorough.contains("starting by explaining"))
        XCTAssertFalse(thorough.contains("Never rephrase"))
        XCTAssertTrue(thorough.contains("Keep every sentence"))
    }

    func testLightKeepsExactWording() {
        let light = SmartCleanup.instructions(style: "", thorough: false)
        XCTAssertTrue(light.contains("Never rephrase"))
        XCTAssertFalse(light.contains("verbal slips"))
        XCTAssertTrue(light.contains("slips of the tongue"))
    }

    func testThoroughAcceptsAFixedSlip() {
        let said = "So why don't you go ahead and work with me through this by starting by explaining everything and giving me a rundown"
        let fixed = "Why don't you go ahead and work through this with me, starting by explaining everything and giving me a rundown."
        XCTAssertTrue(SmartCleanup.accept(input: said, output: fixed, thorough: true))
    }

    func testThoroughFixesGrammar() {
        XCTAssertTrue(SmartCleanup.accept(input: "we was going to the store after the meeting with Sam",
                                          output: "We were going to the store after the meeting with Sam.", thorough: true))
    }

    func testThoroughStillRejectsARewrite() {
        let said = "we're having two different conversations right now and I think we should pick one"
        let rewritten = "We seem to be discussing separate topics, so let's choose a single focus."
        XCTAssertFalse(SmartCleanup.accept(input: said, output: rewritten, thorough: true))
    }

    func testThoroughStillRejectsDroppedSentences() {
        let said = "I finished the slides for Monday. I still need the budget numbers from Priya. Can you remind me to ask her tomorrow morning before standup"
        XCTAssertFalse(SmartCleanup.accept(input: said, output: "I finished the slides for Monday.", thorough: true))
    }

    func testThoroughDropsFillerActually() {
        XCTAssertTrue(SmartCleanup.instructions(style: "", thorough: true).contains("haven't gotten a chance"))
        let said = "I haven't actually gotten a chance to look at the council's list of decisions or the document so go ahead and start looking over this"
        let tidy = "I haven't gotten a chance to look at the council's list of decisions or the document. Start looking over this."
        XCTAssertTrue(SmartCleanup.accept(input: said, output: tidy, thorough: true))
    }

    /// Both levels follow spoken corrections; Thorough's filler rule must not undo that.
    func testCorrectionsWorkAtBothLevels() {
        for thorough in [false, true] {
            let rules = SmartCleanup.instructions(style: "", thorough: thorough)
            XCTAssertTrue(rules.contains("Follow spoken self-corrections"))
            XCTAssertFalse(rules.contains("\"actually, make it Tuesday\")"))
            XCTAssertTrue(SmartCleanup.needsModel("let's meet Monday, actually make it Tuesday", thorough: thorough))
            XCTAssertTrue(SmartCleanup.accept(input: "let's meet Monday, actually make it Tuesday",
                                              output: "Let's meet Tuesday.", thorough: thorough))
        }
    }

    /// Light runs the model when there's a likely slip or a long dictation, and leaves short clean ones to the rules.
    func testLightRunsTheModelWhenThereIsSomethingToFix() {
        XCTAssertTrue(SmartCleanup.needsModel("work with me through this by starting by explaining everything"))
        XCTAssertTrue(SmartCleanup.needsModel(String(repeating: "this is a long dictation ", count: 6)))
        XCTAssertFalse(SmartCleanup.needsModel("we're having two different conversations right now"))
        XCTAssertFalse(SmartCleanup.needsModel("see you soon"))
    }

    func testLightAcceptsAFixedSlip() {
        XCTAssertTrue(SmartCleanup.accept(input: "work with me through this by starting by explaining everything to the team",
                                          output: "Work with me through this, starting by explaining everything to the team.",
                                          thorough: false))
    }
}
