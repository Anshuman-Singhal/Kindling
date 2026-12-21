import AppKit
import Combine
import SwiftUI
import KindlingCore
import KindlingSpeech

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let stateItem = NSMenuItem(title: EmberState.preparing.menuTitle, action: nil, keyEquivalent: "")
    private let accessItem = NSMenuItem(title: "Allow Keyboard Access…", action: #selector(askForAccess), keyEquivalent: "")
    private let lastClipItem = NSMenuItem(title: "Copy Last Dictation", action: #selector(copyLast), keyEquivalent: "")
    private let smartItem = NSMenuItem(title: "Smart Cleanup", action: #selector(toggleSmart), keyEquivalent: "")
    private let snoozeItem = NSMenuItem(title: "Snooze Ember", action: nil, keyEquivalent: "")

    private let hotkeys = HotkeyMonitor()
    private let recorder = Recorder()
    private let transcriber = Transcriber()
    private let pet = PetModel()
    private lazy var petPanel = PetPanelController(model: pet)
    private lazy var barPanel = BarPanelController(model: pet)
    private let setup = SetupModel()
    private let corrections = CorrectionWatcher()
    private let learnItem = NSMenuItem(title: "Learn My Corrections", action: #selector(toggleLearn), keyEquivalent: "")
    private var roomWindow: NSWindow?
    private var setupWindow: NSWindow?
    private var wordsWindow: NSWindow?
    private var accessTimer: Timer?
    private var presenceTimer: Timer?
    private var settingsWatch: AnyCancellable?
    private var lastText = ""
    /// Ember stays on screen this long after pasting, for its happy hop.
    private var lingerUntil = Date.distantPast
    private var lastSize: PetSettings.Size?

    private var smartCleanupOn: Bool {
        get { UserDefaults.standard.object(forKey: "smartCleanup") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "smartCleanup") }
    }
    private var setupDone: Bool {
        get { UserDefaults.standard.bool(forKey: "setupDone") }
        set { UserDefaults.standard.set(newValue, forKey: "setupDone") }
    }

    private(set) var state: EmberState = .preparing {
        didSet {
            pet.state = state
            render()
            updatePresence()
        }
    }

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        pet.openRoom = { [weak self] in self?.openRoom() }
        pet.openSetup = { [weak self] in self?.openSetup() }
        recorder.onLevel = { [weak self] level in self?.pet.push(level: level) }

        hotkeys.onAction = { [weak self] action in self?.handle(action) }
        hotkeys.start()

        lastSize = pet.settings.size
        settingsWatch = pet.$settings.dropFirst().sink { [weak self] settings in
            DispatchQueue.main.async {
                guard let self else { return }
                if settings.size != self.lastSize { self.lastSize = settings.size; self.petPanel.resize() }
                self.render()
                self.updatePresence()
            }
        }

        if CommandLine.arguments.contains("--demo") {
            runDemo()
        } else if !setupDone {
            openSetup()
        } else if !HotkeyMonitor.hasAccessibilityAccess {
            HotkeyMonitor.askForAccessibilityAccess()
        }
        watchForAccess()
        render()
        updatePresence()

        Task {
            do {
                try await transcriber.prepare()
            } catch {
                NSLog("Kindling: speech model failed to load: \(error)")
            }
            if state == .preparing { state = .idle }
        }
    }

    private func buildMenu() {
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

        menu.addItem(item("Ember's Room…", #selector(openRoom), key: ","))
        menu.addItem(item("Personal Words…", #selector(openWords)))
        let snoozeMenu = NSMenu()
        snoozeMenu.addItem(item("For 1 Hour", #selector(snoozeHour)))
        snoozeMenu.addItem(item("Until Tomorrow", #selector(snoozeTomorrow)))
        snoozeMenu.addItem(item("Wake Ember", #selector(wakeEmber)))
        snoozeItem.submenu = snoozeMenu
        menu.addItem(snoozeItem)
        smartItem.target = self
        menu.addItem(smartItem)
        learnItem.target = self
        learnItem.toolTip = "When you fix a word Kindling typed, offer to add it to your personal words"
        menu.addItem(learnItem)
        menu.addItem(.separator())

        menu.addItem(item("Setup Guide…", #selector(openSetup)))
        let about = NSMenuItem(title: "\(AppInfo.name) \(AppInfo.version)", action: nil, keyEquivalent: "")
        about.isEnabled = false
        menu.addItem(about)
        menu.addItem(NSMenuItem(title: "Quit \(AppInfo.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    // MARK: Dictation

    private func handle(_ action: HotkeyMachine.Action) {
        switch action {
        case .startRecording:
            corrections.stop()
            guard Recorder.hasMicrophoneAccess else {
                Task { _ = await Recorder.askForMicrophoneAccess() }
                return
            }
            do {
                pet.resetLevels()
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
                    text = WordList(text: UserDefaults.standard.string(forKey: "wordList") ?? "").apply(to: text)
                    if !text.isEmpty {
                        lastText = text
                        lastClipItem.isHidden = false
                        if Paster.paste(PasteText.prepare(text)) {
                            corrections.watch(pasted: text)
                        }
                        pet.didPaste(text)
                        lingerUntil = Date().addingTimeInterval(PetMood.happyFor + 0.7)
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

    // MARK: Ember and the listening bar on screen

    private func updatePresence() {
        let now = Date()
        let busy = state == .listening || state == .transcribing
        let dictating = busy || now < lingerUntil

        if pet.settings.showListeningBar && busy { barPanel.show() } else { barPanel.hide() }
        if pet.settings.isVisible(at: now, dictating: dictating) { petPanel.show() } else { petPanel.hide() }

        // Check again when the happy hop ends or a snooze runs out. No timer otherwise.
        presenceTimer?.invalidate()
        var next: Date?
        if now < lingerUntil { next = lingerUntil }
        if let until = pet.settings.snoozedUntil, until > now { next = min(next ?? until, until) }
        if let next {
            presenceTimer = Timer.scheduledTimer(withTimeInterval: next.timeIntervalSince(now) + 0.05, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.updatePresence() }
            }
        }
    }

    /// Used by CI to take a screenshot: the room and setup side by side,
    /// with Ember and the listening bar on screen as if you were talking.
    private func runDemo() {
        openRoom()
        openSetup()
        if let screen = NSScreen.main?.visibleFrame {
            roomWindow?.setFrameTopLeftPoint(NSPoint(x: screen.minX + 40, y: screen.maxY - 20))
            setupWindow?.setFrameTopLeftPoint(NSPoint(x: screen.minX + 540, y: screen.maxY - 20))
        }
        for level in [0.2, 0.5, 0.8, 0.4, 0.9, 0.6, 0.3, 0.7, 0.5] as [Float] { pet.push(level: level) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.state = .listening }
    }

    // MARK: Windows

    @objc private func openRoom() {
        if roomWindow == nil {
            roomWindow = makeWindow(title: "Ember's Room", view: RoomView(model: pet))
        }
        present(roomWindow)
    }

    @objc private func openWords() {
        if wordsWindow == nil { wordsWindow = makeWindow(title: "Personal Words", view: WordsView()) }
        present(wordsWindow)
    }

    @objc private func openSetup() {
        setup.step = 0
        if setupWindow == nil {
            setupWindow = makeWindow(title: "Welcome to Kindling", view: SetupView(model: pet, setup: setup) { [weak self] in
                self?.setupDone = true
                self?.setupWindow?.close()
            })
        }
        present(setupWindow)
    }

    private func makeWindow<V: View>(title: String, view: V) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: Menu actions

    @objc private func snoozeHour() { pet.snooze(hours: 1) }
    @objc private func snoozeTomorrow() { pet.snoozeUntilTomorrow() }
    @objc private func wakeEmber() { pet.wake() }

    @objc private func toggleLearn() {
        corrections.isOn.toggle()
        if !corrections.isOn { corrections.stop() }
        render()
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

    /// Restarts the key watcher once access is granted, with no relaunch.
    private func watchForAccess() {
        guard !HotkeyMonitor.hasAccessibilityAccess else { return }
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
        learnItem.state = corrections.isOn ? .on : .off
        let snoozed = pet.settings.isSnoozed(at: Date())
        snoozeItem.title = snoozed ? "Ember is snoozing" : "Snooze Ember"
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
