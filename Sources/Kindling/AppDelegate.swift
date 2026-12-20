import AppKit
import KindlingCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let stateItem = NSMenuItem(title: EmberState.idle.menuTitle, action: nil, keyEquivalent: "")
    private let accessItem = NSMenuItem(title: "Allow Keyboard Access…", action: #selector(askForAccess), keyEquivalent: "")
    private let hotkeys = HotkeyMonitor()
    private let recorder = Recorder()
    private let lastClipItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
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
        lastClipItem.isEnabled = false
        lastClipItem.isHidden = true
        menu.addItem(lastClipItem)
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
        switch action {
        case .startRecording:
            guard Recorder.hasMicrophoneAccess else {
                Task { _ = await Recorder.askForMicrophoneAccess() }
                return
            }
            do {
                try recorder.start()
                state = .listening
            } catch {
                NSLog("Kindling: could not start the microphone: \(error.localizedDescription)")
                state = .idle
            }
        case .finishRecording:
            let clip = recorder.stop()
            state = .idle
            // Transcription comes in the next step. For now, show what was heard.
            if !clip.isTooShort {
                lastClipItem.title = String(format: "Last recording: %.1f s", clip.duration)
                lastClipItem.isHidden = false
            }
        case .cancelRecording:
            _ = recorder.stop()
            state = .idle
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
