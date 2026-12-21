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

    @State private var chatDraft = ""
    @State private var openAtLogin = true
    @State private var sentMessages: [String] = []
    @FocusState private var focused: Field?
    private enum Field { case hold, chat }

    private let stepCount = 6
    private var accent: Color { Color(hex: EmberColors.ramp(model.settings.palette).b) }

    var body: some View {
        VStack(spacing: 0) {
            progress
                .padding(.top, 18)
            Group {
                switch setup.step {
                case 0: welcome
                case 1: microphone
                case 2: keyboard
                case 3: speechModel
                case 4: tryHold
                default: tryHandsFree
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 40)
            .transition(.opacity)
            .id(setup.step)

            footer
        }
        .frame(width: 500, height: 560)
        .tint(accent)
        .animation(.easeOut(duration: 0.2), value: setup.step)
        .onAppear { setup.startWatching() }
        .onDisappear { setup.stopWatching() }
    }

    // MARK: Frame

    /// Six short segments; the current one is longer and in Ember's color.
    private var progress: some View {
        HStack(spacing: 5) {
            ForEach(0..<stepCount, id: \.self) { i in
                Capsule()
                    .fill(i == setup.step ? accent : (i < setup.step ? accent.opacity(0.35) : Color.primary.opacity(0.12)))
                    .frame(width: i == setup.step ? 22 : 8, height: 5)
            }
        }
    }

    private var footer: some View {
        HStack {
            if setup.step > 0 {
                Button("Back") { setup.step -= 1 }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if setup.step < stepCount - 1 {
                Button(setup.step == 0 ? "Get Started" : "Continue") { setup.step += 1 }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            } else {
                Button("Finish") {
                    if openAtLogin != LoginItem.isOn { LoginItem.set(openAtLogin) }
                    finish()
                }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    // MARK: Building blocks

    private func page<Extra: View>(_ mood: PetMood, _ title: String, _ text: String,
                                   @ViewBuilder extra: () -> Extra) -> some View {
        VStack(spacing: 14) {
            Spacer(minLength: 8)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [accent.opacity(0.28), .clear], center: .center, startRadius: 4, endRadius: 64))
                    .frame(width: 128, height: 128)
                EmberView(model: model, size: 76, moodOverride: mood)
            }
            .frame(height: 112)
            Text(title)
                .font(.system(size: 22, weight: .semibold))
            Text(text)
                .font(.system(size: 13.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
            extra()
                .padding(.top, 6)
            Spacer(minLength: 8)
        }
    }

    /// A soft rounded panel for the part you act on.
    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 10) { content() }
            .padding(14)
            .frame(maxWidth: 400)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }

    private func status(_ ok: Bool, _ yes: String, _ no: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ok ? Color.green : Color.secondary)
            Text(ok ? yes : no).font(.system(size: 13, weight: .medium))
            Spacer()
        }
    }

    /// The hotkey drawn as two keycaps.
    private var keys: some View {
        HStack(spacing: 5) {
            keycap("fn")
            Text("+").font(.system(size: 12)).foregroundStyle(.secondary)
            keycap("control")
        }
    }

    private func keycap(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.08), radius: 0, y: 1)
    }

    private func instruction(_ number: Int, _ content: some View) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(Circle().fill(accent))
            content
            Spacer(minLength: 0)
        }
    }

    // MARK: Steps

    private var welcome: some View {
        page(.happy, "Meet Kindling",
             "Talk, and your words appear wherever you're typing. Ember keeps you company. Everything runs on this Mac, and nothing you say leaves it.") {
            HStack(spacing: 8) {
                Text("Hold").font(.system(size: 13)).foregroundStyle(.secondary)
                keys
                Text("to talk").font(.system(size: 13)).foregroundStyle(.secondary)
            }
        }
    }

    private var microphone: some View {
        page(.listening, "Let Kindling hear you",
             "Kindling listens only while you hold or double-tap the dictation keys.") {
            panel {
                status(setup.micAllowed, "Microphone allowed", "Microphone not allowed yet")
                if !setup.micAllowed {
                    Button("Allow Microphone") {
                        Task {
                            _ = await Recorder.askForMicrophoneAccess()
                            setup.micAllowed = Recorder.hasMicrophoneAccess
                            if !setup.micAllowed { SetupModel.openSettings("com.apple.preference.security?Privacy_Microphone") }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var keyboard: some View {
        page(.thinking, "Let Kindling type for you",
             "Turn on Kindling in Accessibility. This lets it notice the hotkey and type your words where your cursor is.") {
            panel {
                status(setup.keysAllowed, "Keyboard access on", "Keyboard access not on yet")
                if !setup.keysAllowed {
                    Button("Open Accessibility Settings") {
                        HotkeyMonitor.askForAccessibilityAccess()
                        SetupModel.openSettings("com.apple.preference.security?Privacy_Accessibility")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Text("Using a Windows keyboard? Use the two keys in the same bottom-left spot: ctrl + the Windows key.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 4) {
                Text("Emoji picker opens when you press fn?").foregroundStyle(.secondary)
                Button("Change it in Keyboard settings") { SetupModel.openSettings("com.apple.Keyboard-Settings.extension") }
                    .buttonStyle(.link)
            }
            .font(.system(size: 11.5))
            .padding(.top, 4)
        }
    }

    private var speechModel: some View {
        let failed = model.modelError != nil
        let ready = model.state != .preparing && !failed
        return page(ready ? .happy : .thinking, "The speech model",
                    "A one-time download of about 0.5 GB. After that, Kindling works fully offline.") {
            panel {
                if failed {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text("The download didn't finish.").font(.system(size: 13, weight: .medium))
                        Spacer()
                        Button("Try Again") { model.retryModel() }
                    }
                } else if ready {
                    status(true, "Speech model ready", "")
                } else {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Downloading. You can keep going.").font(.system(size: 13))
                        Spacer()
                    }
                }
                switch AppleCleaner.status {
                case .available:
                    status(true, "Smart Cleanup on: say “scratch that” to take something back", "")
                case .unavailable(let reason):
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle").foregroundStyle(.secondary)
                        Text("Smart Cleanup: \(reason). Basic cleanup still works.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
        }
    }

    private var tryHold: some View {
        page(.idle, "Try it: hold to talk", "This is the quick way, for a sentence or two.") {
            panel {
                instruction(1, Text("Click in the box below").font(.system(size: 13)))
                instruction(2, HStack(spacing: 6) { Text("Hold").font(.system(size: 13)); keys; Text("and say something").font(.system(size: 13)) })
                instruction(3, Text("Let go, and your words appear").font(.system(size: 13)))
                TextEditor(text: $setup.tryText)
                    .font(.system(size: 13.5))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 64)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(focused == .hold ? accent.opacity(0.7) : Color.primary.opacity(0.12), lineWidth: 1))
                    .focused($focused, equals: .hold)
            }
        }
        .onAppear { focused = .hold }
    }

    private var tryHandsFree: some View {
        page(.listening, "Try it: hands-free",
             "For longer thoughts or messages. Double-tap the keys and talk as long as you like; your words show up live.") {
            panel {
                instruction(1, HStack(spacing: 6) { Text("Double-tap").font(.system(size: 13)); keys; Text("and talk").font(.system(size: 13)) })
                instruction(2, Text("To finish, tap the keys once more").font(.system(size: 13)))
                instruction(3, Text("Or end with “send it” and pause, to send it too").font(.system(size: 13)))
                VStack(alignment: .trailing, spacing: 6) {
                    ForEach(Array(sentMessages.suffix(2).enumerated()), id: \.offset) { _, message in
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(accent))
                            .frame(maxWidth: 300, alignment: .trailing)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if !sentMessages.isEmpty {
                        Label("Sent", systemImage: "checkmark").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: sentMessages)
                TextField("Message", text: $chatDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(Capsule().strokeBorder(focused == .chat ? accent.opacity(0.7) : Color.primary.opacity(0.12), lineWidth: 1))
                    .focused($focused, equals: .chat)
                    .onSubmit {
                        let text = chatDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        sentMessages.append(text)
                        chatDraft = ""
                    }
            }
            Toggle("Open Kindling when you log in", isOn: $openAtLogin)
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .padding(.top, 2)
        }
        .onAppear { focused = .chat; openAtLogin = true }
    }
}
