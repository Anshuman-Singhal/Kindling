import AppKit

/// Quiet system sounds at the moments that matter. Easy to turn off in the menu.
@MainActor
enum Sounds {
    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "sounds") }
    }

    private static func make(_ name: String, _ volume: Float) -> NSSound? {
        let sound = NSSound(named: name)
        sound?.volume = volume
        return sound
    }

    private static let startSound = make("Tink", 0.25)
    private static let doneSound = make("Pop", 0.2)
    private static let sentSound = make("Blow", 0.22)
    private static let cancelSound = make("Bottle", 0.18)
    private static let missSound = make("Funk", 0.14)
    private static let progressSound = make("Glass", 0.12)

    private static func play(_ sound: NSSound?) {
        guard isOn else { return }
        sound?.stop()
        sound?.play()
    }

    /// Kindling started listening (after a real hold or a double-tap, not a stray tap).
    static func listening() { play(startSound) }
    /// Text was pasted.
    static func done() { play(doneSound) }
    /// "Send it": the text was pasted and Return was pressed.
    static func sent() { play(sentSound) }
    /// You cancelled with Esc.
    static func cancelled() { play(cancelSound) }
    /// Nothing usable was heard, or writing it failed.
    static func missed() { play(missSound) }
    /// Ember's progress card appeared.
    static func progress() { play(progressSound) }
}
