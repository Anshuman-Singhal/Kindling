import Foundation

/// Everything you can change about Ember, saved between launches.
public struct PetSettings: Codable, Equatable, Sendable {
    public enum Palette: String, Codable, CaseIterable, Sendable {
        case ember, ocean, forest, rose, mint, violet, sunset, gold, frost, midnight
        public var title: String { rawValue.capitalized }
    }

    public enum Accessory: String, Codable, CaseIterable, Sendable {
        case none, beanie, bow, bandana, catEars, scarf
        case glasses, sunglasses, bowtie
        case topHat, partyHat
        case headphones, flowerCrown, santaHat
        case crown, wizardHat
        case halo
        public var title: String {
            switch self {
            case .none: return "None"
            case .beanie: return "Beanie"
            case .bow: return "Bow"
            case .bandana: return "Bandana"
            case .catEars: return "Cat ears"
            case .scarf: return "Scarf"
            case .glasses: return "Glasses"
            case .sunglasses: return "Sunglasses"
            case .bowtie: return "Bow tie"
            case .topHat: return "Top hat"
            case .partyHat: return "Party hat"
            case .headphones: return "Headphones"
            case .flowerCrown: return "Flower crown"
            case .santaHat: return "Winter hat"
            case .crown: return "Crown"
            case .wizardHat: return "Wizard hat"
            case .halo: return "Halo"
            }
        }
    }

    public enum Trinket: String, Codable, CaseIterable, Sendable {
        case none, star, leaf, heart
        case mug, book
        case marshmallow, musicNote
        case moon, cactus
        case duck, snowflake
        case gem
        public var title: String {
            switch self {
            case .none: return "None"
            case .star: return "Star"
            case .leaf: return "Leaf"
            case .heart: return "Heart"
            case .mug: return "Cocoa mug"
            case .book: return "Book"
            case .marshmallow: return "Marshmallow"
            case .musicNote: return "Music note"
            case .moon: return "Moon"
            case .cactus: return "Cactus"
            case .duck: return "Duck"
            case .snowflake: return "Snowflake"
            case .gem: return "Gem"
            }
        }
    }

    /// Little particles around Ember while it's active.
    public enum Effect: String, Codable, CaseIterable, Sendable {
        case none, sparkles, hearts, snow, fireflies
        public var title: String { rawValue.capitalized }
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

    public var palette: Palette = .ember
    public var accessory: Accessory = .none
    public var trinket: Trinket = .none
    public var effect: Effect = .none
    public var size: Size = .medium
    public var presence: Presence = .whileDictating
    /// The small bar at the bottom of the screen while you dictate.
    public var showListeningBar = true
    /// Keep Ember out of the way while any app is full screen (movies, games, slides).
    public var hideInFullScreen = true
    /// Where Ember sits on screen (bottom-left corner of its window). Nil = default spot.
    public var positionX: Double?
    public var positionY: Double?
    public var snoozedUntil: Date?
    /// Words dictated so far. Ember grows as you use it.
    public var wordsDictated = 0

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case palette, accessory, trinket, effect, size, presence, showListeningBar, hideInFullScreen
        case positionX, positionY, snoozedUntil, wordsDictated
    }

    /// Reads saved settings field by field, so settings from an older or newer
    /// version still load: anything missing or unknown keeps its default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            let found: T?? = try? c.decodeIfPresent(T.self, forKey: key)
            return found.flatMap { $0 } ?? fallback
        }
        palette = get(.palette, palette)
        accessory = get(.accessory, accessory)
        trinket = get(.trinket, trinket)
        effect = get(.effect, effect)
        size = get(.size, size)
        presence = get(.presence, presence)
        showListeningBar = get(.showListeningBar, showListeningBar)
        hideInFullScreen = get(.hideInFullScreen, hideInFullScreen)
        let px: Double?? = try? c.decodeIfPresent(Double.self, forKey: .positionX)
        let py: Double?? = try? c.decodeIfPresent(Double.self, forKey: .positionY)
        let until: Date?? = try? c.decodeIfPresent(Date.self, forKey: .snoozedUntil)
        positionX = px.flatMap { $0 }
        positionY = py.flatMap { $0 }
        snoozedUntil = until.flatMap { $0 }
        wordsDictated = get(.wordsDictated, wordsDictated)
    }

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
        case .none, .beanie, .bow, .bandana, .catEars, .scarf: return 1
        case .glasses, .sunglasses, .bowtie: return 2
        case .topHat, .partyHat: return 3
        case .headphones, .flowerCrown, .santaHat: return 4
        case .crown, .wizardHat: return 5
        case .halo: return 6
        }
    }

    public static func unlockLevel(_ trinket: PetSettings.Trinket) -> Int {
        switch trinket {
        case .none, .star, .leaf, .heart: return 1
        case .mug, .book: return 2
        case .marshmallow, .musicNote: return 3
        case .moon, .cactus: return 4
        case .duck, .snowflake: return 5
        case .gem: return 6
        }
    }

    public static func unlockLevel(_ palette: PetSettings.Palette) -> Int {
        switch palette {
        case .ember, .ocean, .forest, .rose: return 1
        case .mint: return 2
        case .violet, .sunset: return 3
        case .gold: return 4
        case .frost, .midnight: return 5
        }
    }

    public static func unlockLevel(_ effect: PetSettings.Effect) -> Int {
        switch effect {
        case .none, .sparkles: return 1
        case .hearts: return 2
        case .snow: return 3
        case .fireflies: return 4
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
