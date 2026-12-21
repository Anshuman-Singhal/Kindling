import AppKit
import ApplicationServices
import KindlingCore

/// Watches the keyboard system-wide for the dictation chord (Fn + left Control
/// on a Mac keyboard, or Ctrl + Windows key on a Windows keyboard, which macOS
/// sees as left Control + left Command) and feeds a HotkeyMachine. Needs Accessibility access to see key events
/// in other apps.
@MainActor
final class HotkeyMonitor {
    /// Called with each action the machine decides on.
    var onAction: ((HotkeyMachine.Action) -> Void)?
    /// Called once a press turns out to be real dictation: true for double-tap mode, false for hold.
    var onConfirmed: ((_ latched: Bool) -> Void)?

    /// True while dictating in double-tap mode.
    var isLatched: Bool {
        switch machine.state {
        case .latchPressed, .latched: return true
        default: return false
        }
    }

    private var machine = HotkeyMachine()
    private var monitors: [Any] = []
    private var ticker: Timer?
    private var fnDown = false
    private var leftControlDown = false
    private var leftCommandDown = false
    private var chordDown = false

    private static let fnKeyCode: UInt16 = 63
    private static let leftControlKeyCode: UInt16 = 59
    private static let leftCommandKeyCode: UInt16 = 55
    private static let escapeKeyCode: UInt16 = 53
    /// Device-specific bit for the left Control key in the modifier flags.
    private static let leftControlMask: UInt = 0x0000_0001
    /// Device-specific bit for the left Command key (the Windows key on a Windows keyboard).
    private static let leftCommandMask: UInt = 0x0000_0008

    static var hasAccessibilityAccess: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to Accessibility settings.
    static func askForAccessibilityAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func start() {
        stop()
        let flags = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            MainActor.assumeIsolated { self?.flagsChanged(event) }
        }
        let keys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.keyDown(event) }
        }
        // Global monitors only see keys pressed in other apps. These local ones
        // catch the hotkey while a Kindling window is in front too (like the
        // setup guide's practice boxes, or the Stats window).
        let localFlags = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            MainActor.assumeIsolated { self?.flagsChanged(event) }
            return event
        }
        let localKeys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.keyDown(event) }
            return event
        }
        monitors = [flags, keys, localFlags, localKeys].compactMap { $0 }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        ticker?.invalidate()
        ticker = nil
    }

    private func flagsChanged(_ event: NSEvent) {
        switch event.keyCode {
        case Self.fnKeyCode:
            fnDown = event.modifierFlags.contains(.function)
        case Self.leftControlKeyCode:
            leftControlDown = event.modifierFlags.rawValue & Self.leftControlMask != 0
        case Self.leftCommandKeyCode:
            leftCommandDown = event.modifierFlags.rawValue & Self.leftCommandMask != 0
        default:
            return
        }
        let chord = HotkeyChord(stored: UserDefaults.standard.string(forKey: HotkeyChord.defaultsKey))
        let nowDown = chord.isDown(fn: fnDown, leftControl: leftControlDown, leftCommand: leftCommandDown)
        guard nowDown != chordDown else { return }
        chordDown = nowDown
        feed(nowDown ? .chordDown : .chordUp)
    }

    private func keyDown(_ event: NSEvent) {
        feed(event.keyCode == Self.escapeKeyCode ? .escape : .otherKey)
    }

    /// Back to idle, as if the keys were never pressed (used when "send it"
    /// ends a double-tap dictation on its own).
    func reset() {
        machine = HotkeyMachine()
        updateTicker()
    }

    private func feed(_ event: HotkeyMachine.Event) {
        let before = machine.state
        let actions = machine.handle(event, at: ProcessInfo.processInfo.systemUptime)
        actions.forEach { onAction?($0) }
        switch (before, machine.state) {
        case (.holding, .holding), (.latchPressed, .latchPressed), (.latched, .latched), (.latchPressed, .latched):
            break
        case (_, .holding): onConfirmed?(false)
        case (_, .latchPressed): onConfirmed?(true)
        default: break
        }
        updateTicker()
    }

    /// Ticks only while the machine is waiting on time (deciding hold vs tap),
    /// so the app does no work at all when idle.
    private func updateTicker() {
        let needsTime: Bool
        switch machine.state {
        case .pressed, .tapped: needsTime = true
        default: needsTime = false
        }
        if needsTime, ticker == nil {
            ticker = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.feed(.tick) }
            }
        } else if !needsTime {
            ticker?.invalidate()
            ticker = nil
        }
    }
}
