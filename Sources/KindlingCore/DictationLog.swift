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

    public init() {}

    public mutating func add(_ entry: Entry, keepText: Bool, calendar: Calendar = .current) {
        totalWords += entry.words
        totalSeconds += entry.seconds
        days.insert(Self.dayKey(entry.date, calendar))
        if keepText {
            entries.insert(entry, at: 0)
            if entries.count > Self.maxEntries { entries.removeLast(entries.count - Self.maxEntries) }
        }
    }

    public mutating func clearHistory() { entries = [] }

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
