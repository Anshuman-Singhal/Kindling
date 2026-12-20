import AppKit
import KindlingCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let stateItem = NSMenuItem(title: EmberState.idle.menuTitle, action: nil, keyEquivalent: "")
    private let accessItem = NSMenuItem(title: "Allow Keyboard Access…", action: #selector(askForAccess), keyEquivalent: "")
    private let hotkeys = HotkeyMonitor()
    private var accessTimer: Timer?

    private(set) var state: EmberState = .idle {
        didSet { render() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.toolTip = "\(AppInfo.name): hold Fn + left Control to dictate"

        let menu = NSMenu()
        stateItem.isEnabled = false
        menu.addItem(stateItem)
        accessItem.target = self
        menu.addItem(accessItem)
        menu.addItem(.separator())
        let about = NSMenuItem(title: "\(AppInfo.name) \(AppInfo.version)", action: nil, keyEquivalent: "")
        about.isEnabled = false
        menu.addItem(about)
        menu.addItem(NSMenuItem(title: "Quit \(AppInfo.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        hotkeys.onAction = { [weak self] action in self?.handle(action) }
        hotkeys.start()

        if !HotkeyMonitor.hasAccessibilityAccess {
            HotkeyMonitor.askForAccessibilityAccess()
            watchForAccess()
        }
        render()
    }

    private func handle(_ action: HotkeyMachine.Action) {
        // Recording and transcription come in later steps. For now Ember just wakes up.
        switch action {
        case .startRecording: state = .listening
        case .finishRecording, .cancelRecording: state = .idle
        }
    }

    @objc private func askForAccess() {
        HotkeyMonitor.askForAccessibilityAccess()
        watchForAccess()
    }

    /// Restarts the key watcher once the user grants access, with no relaunch.
    private func watchForAccess() {
        accessTimer?.invalidate()
        accessTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard HotkeyMonitor.hasAccessibilityAccess else { return }
                timer.invalidate()
                self?.hotkeys.start()
                self?.render()
            }
        }
    }

    private func render() {
        statusItem?.button?.image = FlameIcon.image(for: state)
        stateItem.title = state.menuTitle
        accessItem.isHidden = HotkeyMonitor.hasAccessibilityAccess
    }
}
