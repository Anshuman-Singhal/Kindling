import AppKit

/// Soft clicks when listening starts and stops. Quiet, and easy to turn off.
@MainActor
enum Sounds {
    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "sounds") }
    }

    private static let start: NSSound? = { let s = NSSound(named: "Tink"); s?.volume = 0.25; return s }()
    private static let stop: NSSound? = { let s = NSSound(named: "Pop"); s?.volume = 0.2; return s }()

    static func listening() { if isOn { start?.stop(); start?.play() } }
    static func done() { if isOn { stop?.stop(); stop?.play() } }
}
