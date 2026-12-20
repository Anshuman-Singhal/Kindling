import SwiftUI
import AVFoundation
import KindlingCore
import KindlingSpeech

/// The short first-run setup: permissions, the speech model, the hotkey, and Ember's room.
@MainActor
final class SetupModel: ObservableObject {
    @Published var step = 0
    @Published var micAllowed = Recorder.hasMicrophoneAccess
    @Published var keysAllowed = HotkeyMonitor.hasAccessibilityAccess
    @Published var tryText = ""
    private var timer: Timer?

    func startWatching() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.micAllowed = Recorder.hasMicrophoneAccess
                self?.keysAllowed = HotkeyMonitor.hasAccessibilityAccess
            }
        }
    }

    func stopWatching() { timer?.invalidate(); timer = nil }

    static func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
    }
}

struct SetupView: View {
    @ObservedObject var model: PetModel
    @ObservedObject var setup: SetupModel
    var finish: () -> Void

    private let stepCount = 5

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch setup.step {
                case 0: welcome
                case 1: microphone
                case 2: keyboard
                case 3: speechModel
                default: tryIt
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 36)

            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<stepCount, id: \.self) { i in
                        Circle().fill(i == setup.step ? Color.primary : Color.primary.opacity(0.2)).frame(width: 6, height: 6)
                    }
                }
                Spacer()
                if setup.step > 0 {
                    Button("Back") { setup.step -= 1 }.buttonStyle(.borderless)
                }
                if setup.step < stepCount - 1 {
                    Button(setup.step == 0 ? "Get started" : "Next") { setup.step += 1 }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Done") { finish() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
        .frame(width: 440, height: 480)
        .onAppear { setup.startWatching() }
        .onDisappear { setup.stopWatching() }
    }

    private func page<Extra: View>(_ mood: PetMood, _ title: String, _ text: String, @ViewBuilder extra: () -> Extra) -> some View {
        VStack(spacing: 16) {
            Spacer(minLength: 10)
            EmberView(model: model, size: 84, moodOverride: mood)
            Text(title).font(.title2.weight(.semibold))
            Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            extra()
            Spacer(minLength: 10)
        }
    }

    private func status(_ ok: Bool, _ yes: String, _ no: String) -> some View {
        Label(ok ? yes : no, systemImage: ok ? "checkmark.circle.fill" : "circle.dashed")
            .foregroundStyle(ok ? Color.green : Color.secondary)
    }

    private var welcome: some View {
        page(.happy, "Meet Kindling",
             "Talk, and your words appear wherever you're typing. Ember keeps you company. Everything runs on this Mac, and nothing you say leaves it.") { EmptyView() }
    }

    private var microphone: some View {
        page(.listening, "Let Kindling hear you",
             "Kindling uses the microphone only while you hold or toggle the dictation keys.") {
            status(setup.micAllowed, "Microphone allowed", "Not allowed yet")
            if !setup.micAllowed {
                Button("Allow Microphone") {
                    Task {
                        _ = await Recorder.askForMicrophoneAccess()
                        setup.micAllowed = Recorder.hasMicrophoneAccess
                        if !setup.micAllowed { SetupModel.openSettings("com.apple.preference.security?Privacy_Microphone") }
                    }
                }
            }
        }
    }

    private var keyboard: some View {
        page(.thinking, "Let Kindling see the hotkey",
             "Turn on Kindling under Accessibility. This lets it notice Fn + left Control and type your words for you.") {
            status(setup.keysAllowed, "Keyboard access on", "Not on yet")
            if !setup.keysAllowed {
                Button("Open Accessibility Settings") {
                    HotkeyMonitor.askForAccessibilityAccess()
                    SetupModel.openSettings("com.apple.preference.security?Privacy_Accessibility")
                }
            }
            Text("If the emoji picker opens when you press Fn, set Keyboard → “Press 🌐 key to” → Do Nothing.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Open Keyboard Settings") { SetupModel.openSettings("com.apple.Keyboard-Settings.extension") }
                .buttonStyle(.link).font(.caption)
        }
    }

    private var speechModel: some View {
        let ready = model.state != .preparing
        return page(ready ? .happy : .thinking, "The speech model",
                    "A one-time download of about half a gigabyte. After that, Kindling works fully offline.") {
            if ready {
                status(true, "Ready", "")
            } else {
                ProgressView().controlSize(.small)
                Text("Downloading… you can keep going.").font(.caption).foregroundStyle(.secondary)
            }
            switch AppleCleaner.status {
            case .available:
                status(true, "Smart Cleanup on: say “scratch that” or “actually…” to fix as you go", "")
                    .font(.caption)
            case .unavailable(let reason):
                Label("Smart Cleanup: \(reason). Basic cleanup still works.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var tryIt: some View {
        page(.idle, "Try it",
             "Click in the box, hold Fn + left Control, say something, and let go. Or double-tap to keep listening, and tap again to stop.") {
            TextEditor(text: $setup.tryText)
                .font(.body)
                .frame(height: 70)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.15)))
            Button("Open Ember's Room") { model.openRoom() }.buttonStyle(.link)
        }
    }
}
