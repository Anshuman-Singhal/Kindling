import AppKit
import Combine
import KindlingCore

/// Shared, observable state for Ember, the listening bar, the room and setup.
@MainActor
final class PetModel: ObservableObject {
    @Published var settings: PetSettings {
        didSet { UserDefaults.standard.set(settings.encoded(), forKey: Self.key) }
    }
    @Published var state: EmberState = .preparing { didSet { lastActivity = Date() } }
    /// Recent loudness values, newest last, for the listening bar.
    /// Words so far while dictating in double-tap mode. Empty otherwise.
    @Published var liveText = ""
    /// "Send it" heard: shows a Send badge, then Sent once Return is pressed.
    enum SendCue { case none, sending, sent }
    @Published var sendCue: SendCue = .none
    @Published private(set) var levels: [Float] = Array(repeating: 0, count: 9)
    @Published private(set) var lastPaste: Date?
    private(set) var lastActivity = Date()

    /// Hooks the app fills in.
    var openRoom: () -> Void = {}
    /// Set when the speech model couldn't be downloaded or loaded.
    @Published var modelError: String?
    var retryModel: () -> Void = {}
    var openSetup: () -> Void = {}

    private static let key = "petSettings"

    init() {
        settings = PetSettings.decode(UserDefaults.standard.data(forKey: Self.key))
    }

    var mood: PetMood {
        PetMood.mood(state: state, lastActivity: lastActivity, lastPaste: lastPaste, now: Date())
    }

    var level: Float { levels.last ?? 0 }
    var growthLevel: Int { PetGrowth.level(forWords: settings.wordsDictated) }

    func push(level: Float) {
        // Light smoothing so the bars move calmly.
        let smoothed = 0.6 * level + 0.4 * (levels.last ?? 0)
        levels = Array(levels.dropFirst()) + [smoothed]
    }

    func resetLevels() { levels = Array(repeating: 0, count: levels.count) }

    func didPaste(_ text: String) {
        settings.addWords(in: text)
        lastPaste = Date()
        // Re-render when the happy hop ends, and again when Ember dozes off.
        DispatchQueue.main.asyncAfter(deadline: .now() + PetMood.happyFor + 0.1) { [weak self] in
            self?.objectWillChange.send()
        }
        scheduleSleepCheck()
    }

    func scheduleSleepCheck() {
        DispatchQueue.main.asyncAfter(deadline: .now() + PetMood.sleepAfter + 1) { [weak self] in
            self?.objectWillChange.send()
        }
    }

    func snooze(hours: Double) { settings.snooze(for: hours * 3600, from: Date()) }

    func snoozeUntilTomorrow() {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))!
        let nineAM = cal.date(byAdding: .hour, value: 9, to: tomorrow)!
        settings.snooze(for: nineAM.timeIntervalSinceNow, from: Date())
    }

    func wake() { settings.wake() }
}
