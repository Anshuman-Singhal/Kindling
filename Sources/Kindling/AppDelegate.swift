import AppKit
import KindlingCore
import KindlingSpeech

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let stateItem = NSMenuItem(title: EmberState.idle.menuTitle, action: nil, keyEquivalent: "")
    private let accessItem = NSMenuItem(title: "Allow Keyboard Access…", action: #selector(askForAccess), keyEquivalent: "")
    private let hotkeys = HotkeyMonitor()
    private let recorder = Recorder()
    private let transcriber = Transcriber()
    private let lastClipItem = NSMenuItem(title: "Copy Last Dictation", action: #selector(copyLast), keyEquivalent: "")
    private var lastText = ""
    private let smartItem = NSMenuItem(title: "Smart Cleanup", action: #selector(toggleSmart), keyEquivalent: "")
    private var smartCleanupOn: Bool {
        get { UserDefaults.standard.object(forKey: "smartCleanup") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "smartCleanup") }
    }
    private var accessTimer: Timer?

    private(set) var state: EmberState = .preparing {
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
        lastClipItem.target = self
        lastClipItem.isHidden = true
        menu.addItem(lastClipItem)
        menu.addItem(.separator())
        smartItem.target = self
        menu.addItem(smartItem)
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

        Task {
            do {
                try await transcriber.prepare()
            } catch {
                NSLog("Kindling: speech model failed to load: \(error)")
            }
            if state == .preparing { state = .idle }
        }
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
            guard !clip.isTooShort else { state = .idle; return }
            state = .transcribing
            Task {
                do {
                    let raw = try await transcriber.transcribe(clip.samples)
                    var text = TextCleaner.clean(raw)
                    if smartCleanupOn, !raw.isEmpty, let smart = await AppleCleaner.clean(raw) {
                        text = smart
                    }
                    if !text.isEmpty {
                        lastText = text
                        lastClipItem.isHidden = false
                        Paster.paste(PasteText.prepare(text))
                    }
                } catch {
                    NSLog("Kindling: transcription failed: \(error)")
                }
                state = .idle
            }
        case .cancelRecording:
            _ = recorder.stop()
            state = .idle
        }
    }

    @objc private func toggleSmart() {
        smartCleanupOn.toggle()
        render()
    }

    @objc private func copyLast() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lastText, forType: .string)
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
        switch AppleCleaner.status {
        case .available:
            smartItem.title = "Smart Cleanup (follows \"scratch that\", \"actually…\")"
            smartItem.isEnabled = true
            smartItem.state = smartCleanupOn ? .on : .off
        case .unavailable(let reason):
            smartItem.title = "Smart Cleanup: \(reason)"
            smartItem.isEnabled = false
            smartItem.state = .off
        }
    }
}
