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
    private let updater = Updater()
    private let updateCard = CardController()
    private let momentCard = CardController()
    private let noticeCard = CardController()
    private let fullScreen = FullScreenWatcher()
    private var askedForKeyboardAccess = false
    /// After restarting into a new version, the update card stays until speech is ready.
    private var showingUpdatedNotice = false
    private let history = HistoryStore()
    private var historyWindow: NSWindow?
    private var statsWindow: NSWindow?
    /// Text that was selected when you started talking, for Edit Mode.
    private var selectionAtStart: String?
    private let updateItem = NSMenuItem(title: "Check for Updates…", action: #selector(updateClicked), keyEquivalent: "")
    private var liveTask: Task<Void, Never>?
    private var recordingConfirmed = false
    /// Set when the live text heard "send it" and ended the dictation itself.
    private var sendArmed = false
    private let liveItem = NSMenuItem(title: "Live Text in Double-Tap Mode", action: #selector(toggleLive), keyEquivalent: "")
    private var liveTextOn: Bool {
        get { UserDefaults.standard.object(forKey: "liveText") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "liveText") }
    }
    private let matchAppItem = NSMenuItem(title: "Match the App You're In", action: #selector(toggleMatchApp), keyEquivalent: "")
    private let fullScreenItem = NSMenuItem(title: "Hide Ember in Full Screen", action: #selector(toggleFullScreenHide), keyEquivalent: "")
    private var matchAppOn: Bool {
        get { UserDefaults.standard.object(forKey: "matchApp") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "matchApp") }
    }
    private let soundsItem = NSMenuItem(title: "Sounds", action: #selector(toggleSounds), keyEquivalent: "")
    private let editItem = NSMenuItem(title: "Edit Selected Text by Voice", action: #selector(toggleEdit), keyEquivalent: "")
    private let autoUpdateItem = NSMenuItem(title: "Install Updates Automatically", action: #selector(toggleAutoUpdate), keyEquivalent: "")
    private var editModeOn: Bool {
        get { UserDefaults.standard.object(forKey: "editMode") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "editMode") }
    }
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
            if oldValue == .preparing, state != .preparing, showingUpdatedNotice { finishUpdatedNotice() }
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
        hotkeys.onConfirmed = { [weak self] latched in self?.confirmed(latched: latched) }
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

        updater.onChange = { [weak self] in self?.render(); self?.showUpdateProgress() }
        fullScreen.onChange = { [weak self] in self?.updatePresence() }
        fullScreen.start()
        if !CommandLine.arguments.contains("--demo") { registerWithSpotlight() }
        if !CommandLine.arguments.contains("--demo") {
            updater.start(canInstallNow: { [weak self] in self?.state == .idle })
        }

        if CommandLine.arguments.contains("--demo") {
            runDemo()
        } else if UserDefaults.standard.bool(forKey: "justUpdated") {
            // macOS treats each new build as a new app for keyboard access.
            UserDefaults.standard.set(false, forKey: "justUpdated")
            showUpdatedNotice()
            if !HotkeyMonitor.hasAccessibilityAccess {
                openSetup()
                setup.step = 2
            }
        } else if !setupDone {
            openSetup()
        } else if !HotkeyMonitor.hasAccessibilityAccess {
            HotkeyMonitor.askForAccessibilityAccess()
        }
        watchForAccess()
        render()
        updatePresence()

        pet.retryModel = { [weak self] in self?.prepareModel() }
        prepareModel()
    }

    /// Downloads (first time) and loads the speech model. If that fails, says so
    /// (in the menu, the setup guide and when you try to dictate) with a way to retry,
    /// instead of looking ready.
    private func prepareModel() {
        pet.modelError = nil
        if state == .idle { state = .preparing }
        Task {
            do {
                try await transcriber.prepare()
            } catch {
                NSLog("Kindling: speech model failed to load: \(error)")
                pet.modelError = "The speech model didn't finish downloading. Check your internet connection and try again."
            }
            if state == .preparing { state = .idle }
            render()
        }
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.toolTip = "\(AppInfo.name): hold Fn + left Control to dictate"

        let menu = NSMenu()
        let stats = NSMenuItem()
        let statsView = NSHostingView(rootView: StatsMenuView(pet: pet, history: history))
        statsView.frame = NSRect(x: 0, y: 0, width: 280, height: statsView.fittingSize.height)
        stats.view = statsView
        menu.addItem(stats)
        menu.addItem(.separator())
        stateItem.isEnabled = false
        menu.addItem(stateItem)
        accessItem.target = self
        menu.addItem(accessItem)
        lastClipItem.target = self
        lastClipItem.isHidden = true
        menu.addItem(lastClipItem)
        menu.addItem(.separator())

        menu.addItem(item("Ember's Room…", #selector(openRoom), key: ","))
        menu.addItem(item("Personal Words & Style…", #selector(openWords)))
        menu.addItem(item("Stats…", #selector(openStats)))
        menu.addItem(item("History…", #selector(openHistory)))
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
        editItem.target = self
        editItem.toolTip = "Select text, hold the keys and say something like “make this friendlier”"
        menu.addItem(editItem)
        liveItem.target = self
        liveItem.toolTip = "Show your words at the bottom of the screen as you talk, when you double-tap to dictate"
        menu.addItem(liveItem)
        matchAppItem.target = self
        matchAppItem.toolTip = "Terminal: no capital or period. Chat apps: no period on one sentence. Code editors: no period on short phrases."
        menu.addItem(matchAppItem)
        fullScreenItem.target = self
        fullScreenItem.toolTip = "Ember steps aside while a movie, game or slides fill the screen"
        menu.addItem(fullScreenItem)
        soundsItem.target = self
        menu.addItem(soundsItem)
        menu.addItem(.separator())

        menu.addItem(item("Setup Guide…", #selector(openSetup)))
        updateItem.target = self
        let updateView = NSHostingView(rootView: UpdateMenuRow(updater: updater))
        updateView.frame = NSRect(x: 0, y: 0, width: 280, height: 54)
        updateItem.view = updateView
        menu.addItem(updateItem)
        autoUpdateItem.target = self
        menu.addItem(autoUpdateItem)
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
            if pet.modelError != nil {
                let m = noticeCard.model
                m.icon = "exclamationmark.triangle.fill"; m.tint = .orange
                m.title = "Speech model isn't ready"
                m.detail = "Trying the download again now. Keep Kindling open."
                m.progress = -1
                let screen = NSScreen.main?.visibleFrame ?? .zero
                noticeCard.show(above: NSPoint(x: screen.midX, y: screen.minY + 56), for: 6)
                prepareModel()
                return
            }
            guard Recorder.hasMicrophoneAccess else {
                Task { _ = await Recorder.askForMicrophoneAccess() }
                return
            }
            do {
                selectionAtStart = editModeOn ? Self.selectedText() : nil
                pet.resetLevels()
                try recorder.start()
                recordingConfirmed = false
                pet.liveText = ""
                state = .listening
            } catch {
                NSLog("Kindling: could not start the microphone: \(error.localizedDescription)")
                state = .idle
            }
        case .finishRecording:
            stopLiveText()
            let clip = recorder.stop()
            guard !clip.isTooShort else { pet.liveText = ""; pet.sendCue = .none; sendArmed = false; state = .idle; return }
            state = .transcribing
            Task {
                do {
                    let heard = try await transcriber.transcribe(clip.samples)
                    let words = WordList(text: UserDefaults.standard.string(forKey: "wordList") ?? "")

                    // Edit Mode: text was selected and you said an instruction.
                    if let selected = selectionAtStart, !selected.isEmpty, SmartCleanup.isEditInstruction(heard),
                       let edited = await AppleCleaner.edit(selected, instruction: words.apply(to: heard)) {
                        if !Paster.paste(edited) { showCantType() }
                        Sounds.done()
                        pet.liveText = ""
                        pet.didPaste(edited)
                        lingerUntil = Date().addingTimeInterval(PetMood.happyFor + 0.7)
                        state = .idle
                        return
                    }

                    let (raw, saidSend) = TextCleaner.takeSendCommand(heard)
                    let pressReturn = saidSend || sendArmed
                    sendArmed = false
                    let thorough = UserDefaults.standard.string(forKey: "cleanupLevel") == "thorough"
                    var text = TextCleaner.clean(raw, thorough: thorough)
                    let style = UserDefaults.standard.string(forKey: "writingStyle") ?? ""
                    // The app you're typing in, so the text can match it.
                    let context = matchAppOn
                        ? AppContext.kind(bundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier) : .other
                    if smartCleanupOn, !raw.isEmpty, SmartCleanup.needsModel(raw, style: style, thorough: thorough),
                       let smart = await AppleCleaner.clean(raw, style: style, context: context, thorough: thorough) {
                        text = smart
                    }
                    text = context.adapt(words.apply(to: text))
                    if text.isEmpty && pressReturn {
                        // Just "send it": send what's already typed.
                        Paster.pressReturn(after: 0.1)
                        Sounds.sent()
                        pet.sendCue = .sent
                        pet.didPaste("")
                    } else if !text.isEmpty {
                        lastText = text
                        lastClipItem.isHidden = false
                        if Paster.paste(pressReturn ? text : PasteText.prepare(text)) {
                            corrections.watch(pasted: text)
                            // A beat for the app to take the paste (chat apps read it a moment later).
                            if pressReturn { Paster.pressReturn(after: 0.35) }
                        } else {
                            showCantType()
                        }
                        if pressReturn { Sounds.sent(); pet.sendCue = .sent } else { Sounds.done() }
                        let wordsBefore = pet.settings.wordsDictated
                        let firstToday = !history.log.dictated(on: Date())
                        history.add(text, seconds: clip.duration)
                        pet.didPaste(text)
                        if let moment = ProgressMoments.moment(wordsBefore: wordsBefore, wordsAfter: pet.settings.wordsDictated,
                                                               firstToday: firstToday, streak: history.log.streak()) {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.showMoment(moment) }
                        }
                        lingerUntil = Date().addingTimeInterval(PetMood.happyFor + 0.7)
                    } else {
                        Sounds.missed()
                    }
                } catch {
                    NSLog("Kindling: transcription failed: \(error)")
                    Sounds.missed()
                }
                if pet.sendCue == .sent {
                    // Let the Sent badge show for a moment, then tidy away.
                    try? await Task.sleep(nanoseconds: 900_000_000)
                }
                pet.liveText = ""
                pet.sendCue = .none
                sendArmed = false
                state = .idle
            }
        case .cancelRecording:
            stopLiveText()
            _ = recorder.stop()
            if recordingConfirmed { Sounds.cancelled() }
            recordingConfirmed = false
            pet.liveText = ""
            state = .idle
        }
    }

    // MARK: Ember and the listening bar on screen

    private func updatePresence() {
        let now = Date()
        let busy = state == .listening || state == .transcribing
        let dictating = busy || now < lingerUntil

        if pet.settings.showListeningBar && busy { barPanel.show() } else { barPanel.hide() }
        if pet.settings.hideInFullScreen { fullScreen.recheck(quietly: true) }
        let stepAside = pet.settings.hideInFullScreen && fullScreen.isFullScreen
        let showEmber = pet.settings.isVisible(at: now, dictating: dictating) && !stepAside
        if showEmber { petPanel.show() } else { petPanel.hide() }
        fullScreen.watchWhileVisible = showEmber && pet.settings.hideInFullScreen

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
        pet.liveText = LiveText.display("So the plan for Saturday is a picnic by the lake. Everyone brings one snack to share, and Sam is bringing the speaker. We'll meet at the north entrance around eleven, and if it rains we'll move it to Sunday instead. Let me know if you can make it and whether you need a ride, because Priya has two extra seats in her car and can pick people up on the way")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.state = .listening }
        // Show the two floating cards as they look mid-update and after a milestone.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self else { return }
            let m = self.updateCard.model
            m.icon = "arrow.down.circle"; m.tint = .accentColor
            m.title = "Downloading update… 45%"; m.detail = "5.2 of 11.6 MB"; m.progress = 0.45
            self.updateCard.show(below: self.menuBarAnchor())
            self.showMoment(.milestone(words: 750), seconds: nil)
            self.pet.sendCue = .sending

            // A sample week, to show the stats card from the menu.
            let sample = "the quick brown fox jumps over the lazy dog "
            for (back, repeats) in [(6, 9), (5, 14), (4, 6), (3, 18), (2, 11), (1, 15), (0, 21)] {
                let date = Calendar.current.date(byAdding: .day, value: -back, to: Date())!
                self.history.add(String(repeating: sample, count: repeats), seconds: Double(repeats) * 3.2, date: date)
            }
            // Show the setup guide's last step on the left, Stats on the right.
            self.setup.step = 5
            if let screen = NSScreen.main?.visibleFrame {
                self.setupWindow?.setFrameTopLeftPoint(NSPoint(x: screen.minX + 20, y: screen.maxY - 10))
            }
            self.openStats()
            if let screen = NSScreen.main?.visibleFrame {
                self.statsWindow?.setFrameTopLeftPoint(NSPoint(x: screen.maxX - 660, y: screen.maxY - 10))
            }
        }
    }

    // MARK: Windows

    @objc private func openRoom() {
        if roomWindow == nil {
            roomWindow = makeWindow(title: "Ember's Room", view: RoomView(model: pet, history: history))
        }
        present(roomWindow)
    }

    @objc private func openWords() {
        if wordsWindow == nil { wordsWindow = makeWindow(title: "Personal Words", view: WordsView()) }
        present(wordsWindow)
    }

    /// A press turned into real dictation (a hold or a double-tap).
    private func confirmed(latched: Bool) {
        guard state == .listening, !recordingConfirmed else { return }
        recordingConfirmed = true
        Sounds.listening()
        if latched && liveTextOn { startLiveText() }
    }

    /// While you dictate in double-tap mode, re-reads the newest audio every
    /// second or so and shows the words in the bar. Nothing is typed until you stop.
    private func startLiveText() {
        liveTask?.cancel()
        liveTask = Task { [weak self] in
            // Older audio is read once and kept; only the newest stretch is re-read.
            var kept = ""
            var keptUpTo = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(LiveText.interval * 1_000_000_000))
                guard let self else { return }
                guard !Task.isCancelled, self.state == .listening, self.hotkeys.isLatched else { continue }
                let samples = self.recorder.snapshot()
                if let cut = LiveText.nextCommit(samples, committedUpTo: keptUpTo) {
                    if let piece = try? await self.transcriber.transcribe(Array(samples[keptUpTo..<cut])) {
                        kept += (kept.isEmpty ? "" : " ") + piece
                    }
                    keptUpTo = cut
                }
                let newest = Array(samples[keptUpTo...])
                var heard = ""
                if Double(newest.count) >= LiveText.minSeconds * AudioClip.sampleRate {
                    guard let text = try? await self.transcriber.transcribe(newest) else { continue }
                    heard = text
                }
                guard !Task.isCancelled, self.state == .listening else { continue }
                let all = [kept, heard].filter { !$0.isEmpty }.joined(separator: " ")
                // "send it" and a pause: show the Send badge, stop and send by itself.
                let (rest, send) = TextCleaner.takeSendCommand(TextCleaner.clean(all))
                if send, LiveText.endsInSilence(self.recorder.snapshot()) {
                    self.pet.liveText = LiveText.display(rest)
                    self.pet.sendCue = .sending
                    self.sendArmed = true
                    self.hotkeys.reset()
                    self.handle(.finishRecording)
                    return
                }
                self.pet.liveText = LiveText.display(TextCleaner.clean(all))
            }
        }
    }

    private func stopLiveText() {
        liveTask?.cancel()
        liveTask = nil
    }

    @objc private func toggleLive() { liveTextOn.toggle(); render() }
    @objc private func toggleMatchApp() { matchAppOn.toggle(); render() }
    @objc private func toggleFullScreenHide() { pet.settings.hideInFullScreen.toggle(); render(); updatePresence() }

    // MARK: Cards

    /// While an update downloads and installs, a card under the menu bar shows how it's going,
    /// so you can close the menu and still see it.
    private func showUpdateProgress() {
        guard !showingUpdatedNotice else { return }
        let t = UpdateText(updater)
        let m = updateCard.model
        m.icon = t.icon; m.title = t.title; m.detail = t.detail; m.progress = t.progress
        switch updater.phase {
        case .downloading, .verifying, .installing, .restarting:
            m.tint = .accentColor
            updateCard.show(below: menuBarAnchor())
        case .failed:
            m.tint = .orange
            updateCard.show(below: menuBarAnchor(), for: 6)
        default:
            updateCard.hide()
        }
    }

    /// Right after restarting into a new version.
    private func showUpdatedNotice() {
        showingUpdatedNotice = true
        let m = updateCard.model
        m.icon = "checkmark.circle.fill"
        m.tint = .green
        m.title = "Updated to Kindling \(AppInfo.version)"
        m.detail = "Getting speech ready…"
        m.progress = -1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.updateCard.show(below: self.menuBarAnchor())
            if self.state != .preparing { self.finishUpdatedNotice() }
        }
    }

    private func finishUpdatedNotice() {
        let m = updateCard.model
        m.progress = nil
        m.detail = "All set. Your words, history and stats carried over."
        updateCard.show(below: menuBarAnchor(), for: 5)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) { [weak self] in self?.showingUpdatedNotice = false }
    }

    /// Kindling couldn't type because macOS hasn't given it keyboard access
    /// (this happens after each update). Say so plainly, instead of failing silently.
    private func showCantType() {
        let m = noticeCard.model
        m.icon = "exclamationmark.triangle.fill"
        m.tint = .orange
        m.title = "Kindling can't type yet"
        m.detail = "Your text is copied, so press ⌘V. Then switch Kindling on in Privacy & Security → Accessibility."
        m.progress = nil
        let screen = NSScreen.main?.visibleFrame ?? .zero
        noticeCard.show(above: NSPoint(x: screen.midX, y: screen.minY + 56), for: 9)
        Sounds.missed()
        if !askedForKeyboardAccess {
            askedForKeyboardAccess = true
            openSetup()
            setup.step = 2
        }
    }

    /// Just under the flame in the menu bar.
    private func menuBarAnchor() -> NSPoint? {
        guard let frame = statusItem?.button?.window?.frame, frame.width > 0 else { return nil }
        return NSPoint(x: frame.midX, y: frame.minY - 4)
    }

    /// Now and then after a dictation: a small progress card above Ember, with a soft chime.
    private func showMoment(_ moment: ProgressMoment, seconds: Double? = 4) {
        let words = pet.settings.wordsDictated
        let level = PetGrowth.level(forWords: words)
        let toNext = PetGrowth.wordsToNextLevel(from: words)
        let next = toNext.map { "\($0.formatted()) words to level \(level + 1)" } ?? "Top level"
        let m = momentCard.model
        m.tint = Color(hex: EmberColors.ramp(pet.settings.palette).c)
        m.progress = ProgressMoments.levelProgress(words: words)
        switch moment {
        case .levelUp(let l):
            let unlocked = PetSettings.Accessory.allCases.filter { PetGrowth.unlockLevel($0) == l }.count
                + PetSettings.Trinket.allCases.filter { PetGrowth.unlockLevel($0) == l }.count
            m.icon = "sparkles"
            m.title = "Ember reached level \(l)"
            m.detail = unlocked > 0 ? "\(unlocked) new things to try in Ember's Room" : next
        case .milestone(let w):
            m.icon = "flame.fill"
            m.title = "\(w.formatted()) words dictated"
            m.detail = "Level \(level) · \(next)"
        case .streak(let d):
            m.icon = "calendar"
            m.title = "\(d)-day streak"
            m.detail = "\(ProgressMoments.duration(minutes: history.log.minutesSaved)) saved vs typing so far"
        }
        if pet.settings.hideInFullScreen && fullScreen.isFullScreen { return }
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let base: NSPoint
        if petPanel.panel.isVisible {
            base = NSPoint(x: petPanel.panel.frame.midX, y: petPanel.panel.frame.maxY - 6)
        } else {
            base = NSPoint(x: screen.midX, y: screen.minY + 56)
        }
        momentCard.show(above: base, for: seconds)
        Sounds.progress()
    }

    @objc private func openStats() {
        if statsWindow == nil { statsWindow = makeWindow(title: "Kindling Stats", view: StatsView(pet: pet, history: history)) }
        present(statsWindow)
    }

    /// Makes sure Spotlight and Launch Services know this copy of Kindling,
    /// once per version, so Cmd-Space finds it however it was installed.
    private func registerWithSpotlight() {
        let key = "spotlightRegisteredVersion"
        guard UserDefaults.standard.string(forKey: key) != AppInfo.version else { return }
        let path = Bundle.main.bundleURL.path
        Task.detached(priority: .background) {
            for (tool, args) in [
                ("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", ["-f", path]),
                ("/usr/bin/mdimport", [path]),
            ] {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: tool)
                p.arguments = args
                try? p.run()
                p.waitUntilExit()
            }
            await MainActor.run { UserDefaults.standard.set(AppInfo.version, forKey: key) }
        }
    }

    @objc private func openHistory() {
        if historyWindow == nil { historyWindow = makeWindow(title: "History", view: HistoryView(history: history)) }
        present(historyWindow)
    }

    @objc private func updateClicked() {
        if case .available = updater.phase { updater.install() } else { updater.check(quietly: false) }
    }

    @objc private func toggleAutoUpdate() { updater.autoInstall.toggle(); render() }
    @objc private func toggleSounds() { Sounds.isOn.toggle(); render() }
    @objc private func toggleEdit() { editModeOn.toggle(); render() }

    /// The text currently selected in the app you're typing in, if it shares it.
    private static func selectedText() -> String? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String, !text.isEmpty else { return nil }
        return text
    }

    @objc private func openSetup() {
        setup.step = 0
        if setupWindow == nil {
            setupWindow = makeWindow(title: "Welcome to Kindling", view: SetupView(model: pet, setup: setup) { [weak self] in
                self?.setupDone = true
                self?.setupWindow?.close()
            })
            // Setup sends you to System Settings for permissions. Keep the guide
            // floating above it, so it doesn't vanish behind Settings at each step.
            setupWindow?.level = .floating
            setupWindow?.hidesOnDeactivate = false
            setupWindow?.collectionBehavior.insert(.moveToActiveSpace)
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
                // Bring the guide back in front once Settings has done its part.
                if let window = self?.setupWindow, window.isVisible { self?.present(window) }
            }
        }
    }

    private func render() {
        statusItem?.button?.image = FlameIcon.image(for: state)
        stateItem.title = pet.modelError != nil ? "Speech model didn't download. Open Setup Guide to retry" : state.menuTitle
        accessItem.isHidden = HotkeyMonitor.hasAccessibilityAccess
        learnItem.state = corrections.isOn ? .on : .off
        soundsItem.state = Sounds.isOn ? .on : .off
        liveItem.state = liveTextOn ? .on : .off
        matchAppItem.state = matchAppOn ? .on : .off
        fullScreenItem.state = pet.settings.hideInFullScreen ? .on : .off
        editItem.state = editModeOn ? .on : .off
        autoUpdateItem.state = updater.autoInstall ? .on : .off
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
