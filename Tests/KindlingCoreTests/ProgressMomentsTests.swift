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

final class WeeklyGraphTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    private func day(_ offset: Int, from base: Date) -> Date {
        cal.date(byAdding: .day, value: offset, to: base)!
    }

    func testLastSevenDaysOldestFirst() {
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        var log = DictationLog()
        log.add(.init(date: today, text: "one two three", seconds: 1), keepText: false, calendar: cal)
        log.add(.init(date: day(-2, from: today), text: "four five", seconds: 1), keepText: false, calendar: cal)
        let week = log.lastDays(7, today: today, calendar: cal)
        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.last?.words, 3)
        XCTAssertEqual(week[4].words, 2)
        XCTAssertEqual(week.first?.words, 0)
    }

    func testWeekOverWeekChange() {
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        var log = DictationLog()
        log.add(.init(date: day(-8, from: today), text: "a b c d", seconds: 1), keepText: false, calendar: cal)
        log.add(.init(date: today, text: "a b c d e f", seconds: 1), keepText: false, calendar: cal)
        let summary = log.weekSummary(today: today, calendar: cal)
        XCTAssertEqual(summary.words, 6)
        XCTAssertEqual(summary.change, 50)
        XCTAssertNil(DictationLog().weekSummary(today: today, calendar: cal).change)
    }

    func testOldSavesStillLoadAndGetDailyCounts() throws {
        let old = #"{"entries":[{"date":0,"text":"hello there friend","seconds":2}],"totalWords":3,"totalSeconds":2,"days":["2001-01-01"]}"#
        let log = try JSONDecoder().decode(DictationLog.self, from: Data(old.utf8))
        XCTAssertEqual(log.totalWords, 3)
        XCTAssertEqual(log.wordsByDay.values.reduce(0, +), 3)
    }
}

final class FullScreenTests: XCTestCase {
    let screen = CGSize(width: 1512, height: 982)

    func testFullScreenWindowOfTheFrontApp() {
        let movie = FullScreen.Window(ownerPID: 42, layer: 0, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982))
        XCTAssertTrue(FullScreen.isFullScreen(windows: [movie], frontPID: 42, screen: screen))
        XCTAssertFalse(FullScreen.isFullScreen(windows: [movie], frontPID: 7, screen: screen))
    }

    func testMaximizedWindowIsNotFullScreen() {
        let zoomed = FullScreen.Window(ownerPID: 42, layer: 0, bounds: CGRect(x: 0, y: 33, width: 1512, height: 949))
        XCTAssertFalse(FullScreen.isFullScreen(windows: [zoomed], frontPID: 42, screen: screen))
    }

    func testOverlaysDoNotCount() {
        let menuBarLayer = FullScreen.Window(ownerPID: 42, layer: 25, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982))
        XCTAssertFalse(FullScreen.isFullScreen(windows: [menuBarLayer], frontPID: 42, screen: screen))
    }

    func testOldSettingsHideEmberInFullScreenByDefault() throws {
        let old = try JSONDecoder().decode(PetSettings.self, from: Data(#"{"palette":"ember"}"#.utf8))
        XCTAssertTrue(old.hideInFullScreen)
    }
}

final class StatsWindowTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func testBarsPerPeriod() {
        var log = DictationLog()
        log.add(.init(date: date(2026, 12, 21), text: "one two three", seconds: 2), keepText: false, calendar: cal)
        log.add(.init(date: date(2026, 11, 3), text: "four five", seconds: 2), keepText: false, calendar: cal)
        let today = date(2026, 12, 21, 15)
        XCTAssertEqual(log.bars(.week, today: today, calendar: cal).count, 7)
        XCTAssertEqual(log.bars(.month, today: today, calendar: cal).count, 30)
        let year = log.bars(.year, today: today, calendar: cal)
        XCTAssertEqual(year.count, 12)
        XCTAssertEqual(year.last?.words, 3)
        XCTAssertTrue(year.last?.isCurrent ?? false)
        XCTAssertEqual(year[10].words, 2)
    }

    func testLongestStreak() {
        var log = DictationLog()
        for d in [1, 2, 3, 7, 8] {
            log.add(.init(date: date(2026, 12, d), text: "hi", seconds: 1), keepText: false, calendar: cal)
        }
        XCTAssertEqual(log.longestStreak(calendar: cal), 3)
    }

    func testCountsAverageLongestAndBusiestHour() {
        var log = DictationLog()
        log.add(.init(date: date(2026, 12, 1, 22), text: "a b c d e f", seconds: 2), keepText: false, calendar: cal)
        log.add(.init(date: date(2026, 12, 1, 9), text: "a b", seconds: 1), keepText: false, calendar: cal)
        XCTAssertEqual(log.dictationCount, 2)
        XCTAssertEqual(log.averageDictation, 4)
        XCTAssertEqual(log.longestDictation, 6)
        XCTAssertEqual(log.busiestHour, 22)
        XCTAssertNil(DictationLog().busiestHour)
    }
}
