import Foundation

/// Now and then, after a dictation, Ember shows a small progress card. These
/// rules decide when, so it feels like a moment and not a nag.
public enum ProgressMoment: Equatable, Sendable {
    /// Ember reached a new level (and new things to wear may have unlocked).
    case levelUp(level: Int)
    /// Another round number of words.
    case milestone(words: Int)
    /// First dictation today, on a streak of 2 days or more.
    case streak(days: Int)
}

public enum ProgressMoments {
    /// Show a card every time you pass a multiple of this many words.
    public static let milestoneEvery = 250

    /// What to celebrate after a dictation, if anything. Level-ups win over
    /// milestones, and milestones over streaks, so at most one card shows.
    public static func moment(wordsBefore: Int, wordsAfter: Int, firstToday: Bool, streak: Int) -> ProgressMoment? {
        let before = PetGrowth.level(forWords: wordsBefore)
        let after = PetGrowth.level(forWords: wordsAfter)
        if after > before { return .levelUp(level: after) }
        if wordsAfter / milestoneEvery > wordsBefore / milestoneEvery {
            return .milestone(words: (wordsAfter / milestoneEvery) * milestoneEvery)
        }
        if firstToday && streak >= 2 { return .streak(days: streak) }
        return nil
    }

    /// How far through the current level you are, from 0 to 1 (1 at the top level).
    public static func levelProgress(words: Int) -> Double {
        let level = PetGrowth.level(forWords: words)
        let t = PetGrowth.thresholds
        guard level < t.count else { return 1 }
        let low = t[level - 1], high = t[level]
        return min(1, max(0, Double(words - low) / Double(high - low)))
    }

    /// "1.5 hr" or "12 min", for time saved.
    public static func duration(minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours = Double(minutes) / 60
        return hours < 10 ? String(format: "%.1f hr", hours) : "\(Int(hours.rounded())) hr"
    }
}
