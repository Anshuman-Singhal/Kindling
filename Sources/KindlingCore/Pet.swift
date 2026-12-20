import Foundation

/// Everything you can change about Ember, saved between launches.
public struct PetSettings: Codable, Equatable, Sendable {
    public enum Palette: String, Codable, CaseIterable, Sendable {
        case ember, ocean, forest, violet, gold, frost
        public var title: String {
            switch self {
            case .ember: return "Ember"
            case .ocean: return "Ocean"
            case .forest: return "Forest"
            case .violet: return "Violet"
            case .gold: return "Gold"
            case .frost: return "Frost"
            }
        }
    }

    public enum Accessory: String, Codable, CaseIterable, Sendable {
        case none, beanie, topHat, scarf, glasses, crown, headphones
        public var title: String {
            switch self {
            case .none: return "None"
            case .beanie: return "Beanie"
            case .topHat: return "Top hat"
            case .scarf: return "Scarf"
            case .glasses: return "Glasses"
            case .crown: return "Crown"
            case .headphones: return "Headphones"
            }
        }
    }

    public enum Trinket: String, Codable, CaseIterable, Sendable {
        case none, star, leaf, moon, mug, marshmallow
        public var title: String {
            switch self {
            case .none: return "None"
            case .star: return "Star"
            case .leaf: return "Leaf"
            case .moon: return "Moon"
            case .mug: return "Cocoa mug"
            case .marshmallow: return "Marshmallow"
            }
        }
    }

    public enum Size: String, Codable, CaseIterable, Sendable {
        case small, medium, large
        public var points: Double {
            switch self {
            case .small: return 44
            case .medium: return 60
            case .large: return 80
            }
        }
    }

    /// When the floating Ember is on screen.
    public enum Presence: String, Codable, CaseIterable, Sendable {
        case whileDictating, always, never
        public var title: String {
            switch self {
            case .whileDictating: return "While I'm talking"
            case .always: return "Always"
            case .never: return "Never (menu bar only)"
            }
        }
    }

    /// Ember's body shape. Three original designs.
    public enum Style: String, Codable, CaseIterable, Sendable {
        case cozy, sleek, wisp
        public var title: String {
            switch self {
            case .cozy: return "Cozy"
            case .sleek: return "Sleek"
            case .wisp: return "Wisp"
            }
        }
    }

    public var style: Style = .cozy
    public var palette: Palette = .ember
    public var accessory: Accessory = .none
    public var trinket: Trinket = .none
    public var size: Size = .medium
    public var presence: Presence = .whileDictating
    /// The small bar at the bottom of the screen while you dictate.
    public var showListeningBar = true
    /// Where Ember sits on screen (bottom-left corner of its window). Nil = default spot.
    public var positionX: Double?
    public var positionY: Double?
    public var snoozedUntil: Date?
    /// Words dictated so far. Ember grows as you use it.
    public var wordsDictated = 0

    public init() {}

    public func isSnoozed(at now: Date) -> Bool {
        guard let until = snoozedUntil else { return false }
        return now < until
    }

    /// Should the floating Ember be on screen right now?
    public func isVisible(at now: Date, dictating: Bool) -> Bool {
        if isSnoozed(at: now) { return false }
        switch presence {
        case .always: return true
        case .whileDictating: return dictating
        case .never: return false
        }
    }

    public mutating func snooze(for seconds: TimeInterval, from now: Date) {
        snoozedUntil = now.addingTimeInterval(seconds)
    }

    public mutating func wake() { snoozedUntil = nil }

    public mutating func addWords(in text: String) {
        wordsDictated += WordErrorRate.words(text).count
    }

    public func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }

    public static func decode(_ data: Data?) -> PetSettings {
        guard let data, let s = try? JSONDecoder().decode(PetSettings.self, from: data) else { return PetSettings() }
        return s
    }
}

/// Ember grows brighter as you dictate, and new things unlock along the way.
public enum PetGrowth {
    /// Words needed to reach each level. Level 1 is where everyone starts.
    public static let thresholds = [0, 500, 2_000, 5_000, 12_000, 25_000, 50_000]

    public static func level(forWords words: Int) -> Int {
        thresholds.lastIndex(where: { words >= $0 }).map { $0 + 1 } ?? 1
    }

    /// Words until the next level, or nil at the top.
    public static func wordsToNextLevel(from words: Int) -> Int? {
        thresholds.first(where: { $0 > words }).map { $0 - words }
    }

    /// The level that unlocks each item. Everything else is free from the start.
    public static func unlockLevel(_ accessory: PetSettings.Accessory) -> Int {
        switch accessory {
        case .crown: return 5
        case .headphones: return 4
        case .topHat: return 3
        case .glasses: return 2
        default: return 1
        }
    }

    public static func unlockLevel(_ trinket: PetSettings.Trinket) -> Int {
        switch trinket {
        case .marshmallow: return 6
        case .moon: return 4
        case .mug: return 3
        case .star: return 2
        default: return 1
        }
    }

    public static func unlockLevel(_ palette: PetSettings.Palette) -> Int {
        switch palette {
        case .frost: return 5
        case .gold: return 4
        case .violet: return 3
        default: return 1
        }
    }
}

/// How Ember looks and moves at this moment.
public enum PetMood: Equatable, Sendable {
    /// Nothing happening for a while: eyes closed, still. No animation, no power use.
    case sleeping
    /// Awake and calm: a still pose.
    case idle
    /// Listening: flickers with your voice.
    case listening
    /// Working out the text.
    case thinking
    /// Just pasted your words: a short happy hop.
    case happy

    /// Only these moods run an animation loop. Everything else is a still image.
    public var animates: Bool {
        switch self {
        case .listening, .thinking, .happy: return true
        case .sleeping, .idle: return false
        }
    }

    public static let sleepAfter: TimeInterval = 120
    public static let happyFor: TimeInterval = 1.5

    public static func mood(state: EmberState, lastActivity: Date, lastPaste: Date?, now: Date) -> PetMood {
        switch state {
        case .listening: return .listening
        case .transcribing: return .thinking
        case .preparing: return .sleeping
        case .idle:
            if let lastPaste, now.timeIntervalSince(lastPaste) < happyFor { return .happy }
            return now.timeIntervalSince(lastActivity) > sleepAfter ? .sleeping : .idle
        }
    }
}
