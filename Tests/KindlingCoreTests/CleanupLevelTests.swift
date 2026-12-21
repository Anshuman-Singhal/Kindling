import XCTest
@testable import KindlingCore

/// New installs start on Thorough; people already using Kindling keep their level.
final class CleanupLevelTests: XCTestCase {
    func testFreshInstallStartsOnThorough() {
        XCTAssertEqual(CleanupLevel.valueToSave(saved: nil, setupDone: false), "thorough")
        XCTAssertTrue(CleanupLevel.isThorough(CleanupLevel.newInstallDefault))
    }

    func testExistingUserWhoNeverPickedStaysOnLight() {
        XCTAssertEqual(CleanupLevel.valueToSave(saved: nil, setupDone: true), "light")
    }

    func testASavedChoiceIsNeverChanged() {
        for done in [false, true] {
            XCTAssertNil(CleanupLevel.valueToSave(saved: "light", setupDone: done))
            XCTAssertNil(CleanupLevel.valueToSave(saved: "thorough", setupDone: done))
        }
        XCTAssertFalse(CleanupLevel.isThorough("light"))
        XCTAssertFalse(CleanupLevel.isThorough(nil))
    }
}

/// Spoken corrections and false starts, from a real dictation.
final class ThoroughCorrectionTests: XCTestCase {
    func testBothLevelsAskForInlineCorrections() {
        for thorough in [false, true] {
            let rules = SmartCleanup.instructions(style: "", thorough: thorough)
            XCTAssertTrue(rules.contains("keep only the replacement"))
            XCTAssertTrue(rules.contains("\"Tuesday, sorry, Wednesday\" becomes \"Wednesday\""))
        }
    }

    func testThoroughAsksToCutFalseStarts() {
        let thorough = SmartCleanup.instructions(style: "", thorough: true)
        XCTAssertTrue(thorough.contains("false starts and restarts"))
        XCTAssertFalse(SmartCleanup.instructions(style: "", thorough: false).contains("false starts and restarts"))
    }

    /// The prompt's examples use other words than the samples, so a model check
    /// on the samples isn't just the model copying the prompt.
    func testPromptExamplesAreNotTheSamples() {
        let thorough = SmartCleanup.instructions(style: "", thorough: true)
        for phrase in ["proposed actually", "Karman", "where just where", "started to what"] {
            XCTAssertFalse(thorough.contains(phrase), phrase)
        }
    }

    func testSafetyCheckTakesTheCleanSamples() {
        for sample in CleanupSamples.thorough {
            XCTAssertTrue(SmartCleanup.needsModel(sample.said, thorough: true), sample.name)
            XCTAssertTrue(SmartCleanup.accept(input: sample.said, output: sample.expected, thorough: true), sample.name)
        }
    }

    func testCleanSampleKeepsWhatWasMeant() {
        let sample = CleanupSamples.thorough[0]
        XCTAssertTrue(sample.expected.contains("started what the Karman Council found, discovered and proposed I should do"))
        XCTAssertFalse(sample.expected.contains("decided"))
        XCTAssertFalse(sample.expected.contains("where just where"))
        // A summary of the same dictation is still turned away.
        XCTAssertFalse(SmartCleanup.accept(input: sample.said,
                                           output: "We switched to Opus 5.6. Where are we on the Karman Council work and open loops?",
                                           thorough: true))
    }
}
