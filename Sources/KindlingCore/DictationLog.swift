import Foundation

/// Your recent dictations and the numbers behind them, kept only on this Mac.
public struct DictationLog: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public let date: Date
        public let text: String
        /// Seconds of speech it took.
        public let seconds: Double
        public var words: Int { WordErrorRate.words(text).count }

        public init(date: Date, text: String, seconds: Double) {
            self.date = date; self.text = text; self.seconds = seconds
        }
    }

    public static let maxEntries = 100
    /// Typical typing speed, used to estimate time saved.
    public static let typingWPM = 40.0

    public private(set) var entries: [Entry] = []
    /// Totals that outlive the trimmed list.
    public private(set) var totalWords = 0
    public private(set) var totalSeconds = 0.0
    /// Days (as "yyyy-MM-dd") you dictated on, for the streak.
    public private(set) var days: Set<String> = []
    /// Words dictated on each day ("yyyy-MM-dd"), for the weekly graph.
    public private(set) var wordsByDay: [String: Int] = [:]
    /// Words dictated in each hour of the day (0 to 23), for "when you talk".
    public private(set) var wordsByHour: [Int] = Array(repeating: 0, count: 24)
    /// How many dictations, ever.
    public private(set) var dictationCount = 0
    /// The longest single dictation, in words.
    public private(set) var longestDictation = 0

    public init() {}

    enum CodingKeys: String, CodingKey {
        case entries, totalWords, totalSeconds, days, wordsByDay, wordsByHour, dictationCount, longestDictation
    }

    /// Reads history saved by any version. Older saves have no daily counts,
    /// so those are rebuilt from the dictations kept in the list.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = try c.decodeIfPresent([Entry].self, forKey: .entries) ?? []
        totalWords = try c.decodeIfPresent(Int.self, forKey: .totalWords) ?? 0
        totalSeconds = try c.decodeIfPresent(Double.self, forKey: .totalSeconds) ?? 0
        days = try c.decodeIfPresent(Set<String>.self, forKey: .days) ?? []
        if let saved = try c.decodeIfPresent([String: Int].self, forKey: .wordsByDay) {
            wordsByDay = saved
        } else {
            for e in entries { wordsByDay[Self.dayKey(e.date, .current), default: 0] += e.words }
        }
        // Newer numbers, rebuilt from the kept dictations when an older save lacks them.
        if let hours = try c.decodeIfPresent([Int].self, forKey: .wordsByHour), hours.count == 24 {
            wordsByHour = hours
        } else {
            for e in entries { wordsByHour[Calendar.current.component(.hour, from: e.date)] += e.words }
        }
        dictationCount = try c.decodeIfPresent(Int.self, forKey: .dictationCount) ?? entries.count
        longestDictation = try c.decodeIfPresent(Int.self, forKey: .longestDictation)
            ?? entries.map(\.words).max() ?? 0
    }

    public mutating func add(_ entry: Entry, keepText: Bool, calendar: Calendar = .current) {
        totalWords += entry.words
        totalSeconds += entry.seconds
        days.insert(Self.dayKey(entry.date, calendar))
        wordsByDay[Self.dayKey(entry.date, calendar), default: 0] += entry.words
        wordsByHour[calendar.component(.hour, from: entry.date)] += entry.words
        dictationCount += 1
        longestDictation = max(longestDictation, entry.words)
        trimOldDays(before: entry.date, calendar: calendar)
        if keepText {
            entries.insert(entry, at: 0)
            if entries.count > Self.maxEntries { entries.removeLast(entries.count - Self.maxEntries) }
        }
    }

    public mutating func clearHistory() { entries = [] }

    /// Keeps about a year of daily counts, so the file stays small.
    private mutating func trimOldDays(before date: Date, calendar: Calendar) {
        guard wordsByDay.count > 400, let cutoff = calendar.date(byAdding: .day, value: -370, to: date) else { return }
        let key = Self.dayKey(cutoff, calendar)
        wordsByDay = wordsByDay.filter { $0.key >= key }
    }

    /// One day on the weekly graph.
    public struct Day: Equatable, Sendable, Identifiable {
        public let date: Date
        public let words: Int
        public var id: Date { date }
    }

    /// Words per day for the last `count` days, oldest first, ending today.
    public func lastDays(_ count: Int, today: Date = Date(), calendar: Calendar = .current) -> [Day] {
        let start = calendar.startOfDay(for: today)
        return (0..<count).reversed().compactMap { back in
            guard let d = calendar.date(byAdding: .day, value: -back, to: start) else { return nil }
            return Day(date: d, words: wordsByDay[Self.dayKey(d, calendar)] ?? 0)
        }
    }

    /// Words in the last 7 days, and how that compares with the 7 days before
    /// (nil when there's nothing to compare with).
    public func weekSummary(today: Date = Date(), calendar: Calendar = .current) -> (words: Int, change: Int?) {
        let fortnight = lastDays(14, today: today, calendar: calendar)
        let previous = fortnight.prefix(7).reduce(0) { $0 + $1.words }
        let current = fortnight.suffix(7).reduce(0) { $0 + $1.words }
        guard previous > 0 else { return (current, nil) }
        return (current, Int(((Double(current) - Double(previous)) / Double(previous) * 100).rounded()))
    }

    // MARK: For the Stats window

    public enum Period: String, CaseIterable, Sendable {
        case week = "Week", month = "Month", year = "Year"
    }

    /// One bar on the main chart: a day (week, month) or a month (year).
    public struct Bar: Equatable, Sendable, Identifiable {
        public let start: Date
        public let words: Int
        public let isCurrent: Bool
        public var id: Date { start }
    }

    /// Bars for a period, oldest first: 7 days, 30 days, or 12 months.
    public func bars(_ period: Period, today: Date = Date(), calendar: Calendar = .current) -> [Bar] {
        switch period {
        case .week, .month:
            let days = lastDays(period == .week ? 7 : 30, today: today, calendar: calendar)
            return days.map { Bar(start: $0.date, words: $0.words, isCurrent: calendar.isDate($0.date, inSameDayAs: today)) }
        case .year:
            let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: today))!
            return (0..<12).reversed().compactMap { back in
                guard let start = calendar.date(byAdding: .month, value: -back, to: thisMonth),
                      let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
                var words = 0
                var d = start
                while d < end {
                    words += wordsByDay[Self.dayKey(d, calendar)] ?? 0
                    d = calendar.date(byAdding: .day, value: 1, to: d)!
                }
                return Bar(start: start, words: words, isCurrent: back == 0)
            }
        }
    }

    /// The longest run of days in a row you dictated, ever.
    public func longestStreak(calendar: Calendar = .current) -> Int {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let dates = days.compactMap { formatter.date(from: $0) }.sorted()
        var best = 0, run = 0
        var previous: Date?
        for d in dates {
            if let p = previous, let next = calendar.date(byAdding: .day, value: 1, to: p), calendar.isDate(next, inSameDayAs: d) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = d
        }
        return best
    }

    /// Average words per dictation.
    public var averageDictation: Int {
        dictationCount == 0 ? 0 : Int((Double(totalWords) / Double(dictationCount)).rounded())
    }

    /// The hour you dictate the most in, or nil before any dictation.
    public var busiestHour: Int? {
        guard let top = wordsByHour.max(), top > 0 else { return nil }
        return wordsByHour.firstIndex(of: top)
    }

    /// Whether you dictated on that day.
    public func dictated(on date: Date, calendar: Calendar = .current) -> Bool {
        days.contains(Self.dayKey(date, calendar))
    }

    /// Words per minute while speaking.
    public var wordsPerMinute: Int {
        totalSeconds < 1 ? 0 : Int((Double(totalWords) / (totalSeconds / 60)).rounded())
    }

    /// Minutes saved compared with typing the same words.
    public var minutesSaved: Int {
        max(0, Int((Double(totalWords) / Self.typingWPM - totalSeconds / 60).rounded()))
    }

    /// Days in a row, ending today or yesterday, that you dictated.
    public func streak(today: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = today
        if !days.contains(Self.dayKey(day, calendar)) {
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        var count = 0
        while days.contains(Self.dayKey(day, calendar)) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    static func dayKey(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
