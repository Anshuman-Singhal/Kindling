import SwiftUI
import KindlingCore
import KindlingSpeech

/// All of Kindling's on/off settings in one place, instead of a long menu.
struct SettingsView: View {
    @ObservedObject var model: PetModel

    @AppStorage(HotkeyChord.defaultsKey) private var chord = HotkeyChord.either.rawValue
    @AppStorage("smartCleanup") private var smartCleanup = true
    @AppStorage("screenWords") private var screenWords = true
    @AppStorage("matchApp") private var matchApp = true
    @AppStorage("learnCorrections") private var learnCorrections = true
    @AppStorage("editMode") private var editMode = true
    @AppStorage("liveText") private var liveText = true
    @AppStorage("sounds") private var sounds = true
    @AppStorage("autoInstallUpdates") private var autoUpdate = false
    @State private var openAtLogin = LoginItem.isOn

    var body: some View {
        Form {
            Section {
                Picker("Keys", selection: $chord) {
                    ForEach(HotkeyChord.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.radioGroup)
            } header: {
                Text("Dictation keys")
            } footer: {
                note("The two keys at the bottom left. Hold them to talk, or double-tap them to talk hands-free and tap once more to stop. Esc cancels.")
            }

            Section("Typing") {
                // Shown off (and greyed out) on Macs that can't run Apple's model.
                row("Smart Cleanup", smartCleanupNote, smartCleanupAvailable ? $smartCleanup : .constant(false))
                    .disabled(!smartCleanupAvailable)
                row("Screen Words", "Spells names and terms the way they appear on your screen. Never reads password fields, and keeps nothing.", $screenWords)
                row("Match the app you're in", "Terminal: no capital or period. Chat apps: no closing period. Code editors: no period on short phrases. Works the same whether you hold or double-tap.", $matchApp)
                row("Learn my corrections", "When you fix a word Kindling typed, offers to add it to your personal words.", $learnCorrections)
                row("Edit selected text by voice", "Select text, hold the keys and say something like “make this friendlier”.", $editMode)
                row("Live text in double-tap mode", "Shows your words at the bottom of the screen as you talk.", $liveText)
            }

            Section("Ember") {
                row("Hide Ember in full screen", "Ember steps aside while a movie, game or slides fill the screen.", $model.settings.hideInFullScreen)
                row("Sounds", "Quiet sounds when Kindling starts, finishes or sends.", $sounds)
            }

            Section("General") {
                Toggle("Open Kindling when you log in", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in LoginItem.set(on) }
                Toggle("Install updates automatically", isOn: $autoUpdate)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 640)
        .onAppear { openAtLogin = LoginItem.isOn }
    }

    private var smartCleanupAvailable: Bool {
        if case .available = AppleCleaner.status { return true }
        return false
    }

    private var smartCleanupNote: String {
        switch AppleCleaner.status {
        case .available: return "Follows “scratch that” and “actually…”, and tidies lists and numbers, using Apple's on-device model."
        case .unavailable(let reason): return reason
        }
    }

    private func row(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
