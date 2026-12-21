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

    public init() {}

    enum CodingKeys: String, CodingKey { case entries, totalWords, totalSeconds, days, wordsByDay }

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
    }

    public mutating func add(_ entry: Entry, keepText: Bool, calendar: Calendar = .current) {
        totalWords += entry.words
        totalSeconds += entry.seconds
        days.insert(Self.dayKey(entry.date, calendar))
        wordsByDay[Self.dayKey(entry.date, calendar), default: 0] += entry.words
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
