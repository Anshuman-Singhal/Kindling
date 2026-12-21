import XCTest
@testable import KindlingCore

final class ProgressMomentsTests: XCTestCase {
    func testLevelUpWins() {
        XCTAssertEqual(ProgressMoments.moment(wordsBefore: 490, wordsAfter: 510, firstToday: true, streak: 5), .levelUp(level: 2))
    }

    func testMilestoneEveryTwoHundredFiftyWords() {
        XCTAssertEqual(ProgressMoments.moment(wordsBefore: 740, wordsAfter: 760, firstToday: false, streak: 1), .milestone(words: 750))
        XCTAssertNil(ProgressMoments.moment(wordsBefore: 760, wordsAfter: 790, firstToday: false, streak: 1))
    }

    func testStreakOnlyOnTheFirstDictationOfTheDay() {
        XCTAssertEqual(ProgressMoments.moment(wordsBefore: 10, wordsAfter: 20, firstToday: true, streak: 3), .streak(days: 3))
        XCTAssertNil(ProgressMoments.moment(wordsBefore: 10, wordsAfter: 20, firstToday: false, streak: 3))
        XCTAssertNil(ProgressMoments.moment(wordsBefore: 10, wordsAfter: 20, firstToday: true, streak: 1))
    }

    func testLevelProgress() {
        XCTAssertEqual(ProgressMoments.levelProgress(words: 0), 0)
        XCTAssertEqual(ProgressMoments.levelProgress(words: 250), 0.5, accuracy: 0.001)
        XCTAssertEqual(ProgressMoments.levelProgress(words: 1_250), 0.5, accuracy: 0.001)
        XCTAssertEqual(ProgressMoments.levelProgress(words: 99_000), 1)
    }

    func testDurations() {
        XCTAssertEqual(ProgressMoments.duration(minutes: 12), "12 min")
        XCTAssertEqual(ProgressMoments.duration(minutes: 90), "1.5 hr")
        XCTAssertEqual(ProgressMoments.duration(minutes: 900), "15 hr")
    }

    func testDictatedOnADay() {
        var log = DictationLog()
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(log.dictated(on: day))
        log.add(.init(date: day, text: "hello there", seconds: 1), keepText: false)
        XCTAssertTrue(log.dictated(on: day))
    }
}
