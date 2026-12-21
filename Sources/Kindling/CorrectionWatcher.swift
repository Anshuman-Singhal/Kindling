import AppKit
import ApplicationServices
import SwiftUI
import KindlingCore

/// After Kindling types something, briefly watches that same text field.
/// If you fix one of the words it typed, it asks whether to add the fix to
/// your personal words. It reads only the field you were typing in, only for
/// 30 seconds after a paste, and saves nothing unless you say yes.
@MainActor
final class CorrectionWatcher {
    static let watchFor: TimeInterval = 30
    static let checkEvery: TimeInterval = 1.5

    var isOn: Bool {
        get { UserDefaults.standard.object(forKey: "learnCorrections") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "learnCorrections") }
    }

    private var timer: Timer?
    private var element: AXUIElement?
    private var pasted = ""
    private var before = ""
    private var lastSeen = ""
    private var started = Date()
    private var asked: Set<String> = []
    private let prompt = CorrectionPrompt()

    /// Call right after pasting. Waits a moment for the paste to land, then
    /// remembers how the field looks.
    func watch(pasted text: String) {
        stop()
        guard isOn, HotkeyMonitor.hasAccessibilityAccess else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, let field = Self.focusedField(),
                  field.text.contains(text.trimmingCharacters(in: .whitespaces)) else { return }
            let value = field.text
            self.element = field.element
            self.pasted = text
            self.before = value
            self.lastSeen = value
            self.started = Date()
            self.timer = Timer.scheduledTimer(withTimeInterval: Self.checkEvery, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        element = nil
    }

    private func check() {
        guard Date().timeIntervalSince(started) < Self.watchFor,
              let element, let field = Self.focusedField(), CFEqual(field.element, element) else {
            stop(); return
        }
        let value = field.text
        // Wait until you've paused typing for a moment before judging.
        defer { lastSeen = value }
        guard value == lastSeen, value != before else { return }

        let known = WordList(text: UserDefaults.standard.string(forKey: "wordList") ?? "")
        let fixes = CorrectionFinder.find(pasted: pasted, before: before, after: value, known: known)
            .filter { !asked.contains($0.heard.lowercased()) }
        guard let fix = fixes.first else { return }
        asked.insert(fix.heard.lowercased())
        stop()
        prompt.ask(fix) { add in
            guard add else { return }
            let current = UserDefaults.standard.string(forKey: "wordList") ?? ""
            UserDefaults.standard.set(WordList.adding(fix, to: current), forKey: "wordList")
        }
    }

    /// The text field you're typing in, and its text, if the app shares it.
    private static func focusedField() -> (element: AXUIElement, text: String)? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success,
              let text = value as? String else { return nil }
        return (element: element, text: text)
    }
}

/// The small "Add to your words?" card near the bottom of the screen.
@MainActor
final class CorrectionPrompt {
    private var panel: FloatingPanel?
    private var dismissWork: DispatchWorkItem?

    func ask(_ fix: CorrectionFinder.Correction, answer: @escaping (Bool) -> Void) {
        close()
        let size = NSSize(width: 330, height: 64)
        let panel = FloatingPanel(size: size, clickThrough: false)
        panel.isMovableByWindowBackground = false
        let view = CorrectionCard(fix: fix) { [weak self] add in
            answer(add)
            self?.close()
        }
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.minY + 60))
        }
        self.panel = panel
        PanelMotion.show(panel, rise: 8)

        // Goes away on its own if you ignore it; nothing is saved then.
        let work = DispatchWorkItem { [weak self] in self?.close() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }

    func close() {
        dismissWork?.cancel()
        if let panel { PanelMotion.hide(panel) }
        panel = nil
    }
}

struct CorrectionCard: View {
    let fix: CorrectionFinder.Correction
    let answer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Add “\(fix.written)” to your words?").font(.system(size: 13, weight: .semibold))
                Text(fix.heard.caseInsensitiveCompare(fix.written) == .orderedSame
                     ? "Always spell it this way"
                     : "Kindling heard “\(fix.heard)”")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("No") { answer(false) }.buttonStyle(.borderless)
            Button("Add") { answer(true) }.buttonStyle(.borderedProminent).controlSize(.small)
        }
        .padding(.horizontal, 14)
        .frame(width: 320, height: 54)
        .background(RoundedRectangle(cornerRadius: 14).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.1)))
        .frame(width: 330, height: 64)
    }
}
