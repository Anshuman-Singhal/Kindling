import XCTest
@testable import KindlingCore

final class PetTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func testSnoozeHidesUntilTimeRunsOut() {
        var pet = PetSettings()
        XCTAssertTrue(pet.isVisible(at: t0, dictating: true))
        pet.snooze(for: 3600, from: t0)
        XCTAssertFalse(pet.isVisible(at: t0.addingTimeInterval(60), dictating: true))
        XCTAssertTrue(pet.isVisible(at: t0.addingTimeInterval(3601), dictating: true))
    }

    func testWakeEndsSnoozeEarly() {
        var pet = PetSettings()
        pet.snooze(for: 3600, from: t0)
        pet.wake()
        XCTAssertTrue(pet.isVisible(at: t0.addingTimeInterval(10), dictating: true))
    }

    func testComesAndGoesWithDictationByDefault() {
        let pet = PetSettings()
        XCTAssertTrue(pet.isVisible(at: t0, dictating: true))
        XCTAssertFalse(pet.isVisible(at: t0, dictating: false))
    }

    func testAlwaysAndNever() {
        var pet = PetSettings()
        pet.presence = .always
        XCTAssertTrue(pet.isVisible(at: t0, dictating: false))
        pet.presence = .never
        XCTAssertFalse(pet.isVisible(at: t0, dictating: true))
    }

    func testSettingsSurviveSaving() {
        var pet = PetSettings()
        pet.palette = .violet
        pet.accessory = .scarf
        pet.trinket = .leaf
        pet.effect = .snow
        pet.positionX = 120; pet.positionY = 80
        pet.wordsDictated = 42
        XCTAssertEqual(PetSettings.decode(pet.encoded()), pet)
    }

    func testOldSavedSettingsStillLoad() {
        // Settings saved by an earlier version, with a field that no longer exists.
        let old = Data(#"{"palette":"ocean","accessory":"scarf","trinket":"leaf","size":"large","style":"wisp","wordsDictated":12}"#.utf8)
        let pet = PetSettings.decode(old)
        XCTAssertEqual(pet.palette, .ocean)
        XCTAssertEqual(pet.accessory, .scarf)
        XCTAssertEqual(pet.wordsDictated, 12)
    }

    func testBadSavedDataGivesDefaults() {
        XCTAssertEqual(PetSettings.decode(Data("nonsense".utf8)), PetSettings())
        XCTAssertEqual(PetSettings.decode(nil), PetSettings())
    }

    func testCountsDictatedWords() {
        var pet = PetSettings()
        pet.addWords(in: "Send the report by Friday.")
        XCTAssertEqual(pet.wordsDictated, 5)
    }

    func testLevelsGrowWithWords() {
        XCTAssertEqual(PetGrowth.level(forWords: 0), 1)
        XCTAssertEqual(PetGrowth.level(forWords: 499), 1)
        XCTAssertEqual(PetGrowth.level(forWords: 500), 2)
        XCTAssertEqual(PetGrowth.level(forWords: 1_000_000), PetGrowth.thresholds.count)
        XCTAssertEqual(PetGrowth.wordsToNextLevel(from: 400), 100)
        XCTAssertNil(PetGrowth.wordsToNextLevel(from: 1_000_000))
    }

    func testEveryLockedItemIsReachable() {
        let top = PetGrowth.thresholds.count
        for a in PetSettings.Accessory.allCases { XCTAssertLessThanOrEqual(PetGrowth.unlockLevel(a), top) }
        for t in PetSettings.Trinket.allCases { XCTAssertLessThanOrEqual(PetGrowth.unlockLevel(t), top) }
        for p in PetSettings.Palette.allCases { XCTAssertLessThanOrEqual(PetGrowth.unlockLevel(p), top) }
        for e in PetSettings.Effect.allCases { XCTAssertLessThanOrEqual(PetGrowth.unlockLevel(e), top) }
        XCTAssertEqual(PetGrowth.unlockLevel(PetSettings.Palette.ember), 1, "the default look is always available")
        XCTAssertEqual(PetGrowth.unlockLevel(PetSettings.Accessory.none), 1)
        XCTAssertEqual(PetGrowth.unlockLevel(PetSettings.Trinket.none), 1)
        XCTAssertEqual(PetGrowth.unlockLevel(PetSettings.Effect.none), 1)
        // Plenty to play with from day one.
        XCTAssertGreaterThanOrEqual(PetSettings.Accessory.allCases.filter { PetGrowth.unlockLevel($0) == 1 }.count, 5)
    }

    func testMoods() {
        XCTAssertEqual(PetMood.mood(state: .listening, lastActivity: t0, lastPaste: nil, now: t0), .listening)
        XCTAssertEqual(PetMood.mood(state: .transcribing, lastActivity: t0, lastPaste: nil, now: t0), .thinking)
        XCTAssertEqual(PetMood.mood(state: .idle, lastActivity: t0, lastPaste: t0, now: t0.addingTimeInterval(1)), .happy)
        XCTAssertEqual(PetMood.mood(state: .idle, lastActivity: t0, lastPaste: t0, now: t0.addingTimeInterval(5)), .idle)
        XCTAssertEqual(PetMood.mood(state: .idle, lastActivity: t0, lastPaste: nil, now: t0.addingTimeInterval(600)), .sleeping)
    }

    func testOnlyActiveMoodsAnimate() {
        XCTAssertFalse(PetMood.sleeping.animates)
        XCTAssertFalse(PetMood.idle.animates)
        XCTAssertTrue(PetMood.listening.animates)
    }
}
