import AppKit
import KindlingCore

/// Types text at the cursor in whatever app is in front: puts it on the
/// clipboard, presses Cmd+V, then puts your old clipboard back.
@MainActor
enum Paster {
    private static let vKeyCode: CGKeyCode = 9

    /// Returns false if it couldn't paste (no Accessibility access); the text is
    /// then left on the clipboard so you can paste it yourself.
    @discardableResult
    static func paste(_ text: String) -> Bool {
        let board = NSPasteboard.general
        let saved = snapshot(of: board)

        board.clearContents()
        board.setString(text, forType: .string)
        let ourChange = board.changeCount

        guard HotkeyMonitor.hasAccessibilityAccess else { return false }

        let source = CGEventSource(stateID: .combinedSessionState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }

        // Give the app time to read the clipboard before we put the old one back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard PasteText.shouldRestoreClipboard(changeCountAfterOurWrite: ourChange,
                                                   changeCountNow: board.changeCount) else { return }
            restore(saved, to: board)
        }
        return true
    }

    /// Presses Return in the app in front, for "send it".
    ///
    /// Waits until Fn, Control, Option and Command are all let go first. In
    /// double-tap mode you stop by tapping Fn + Control, and a Return pressed
    /// while those are still down arrives as Control+Return, which most chat
    /// apps ignore. The event also carries no modifier flags of its own.
    static func pressReturn(after delay: TimeInterval) {
        let held: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskCommand, .maskAlternate, .maskShift]
        func modifiersDown() -> Bool {
            !CGEventSource.flagsState(.combinedSessionState).intersection(held).isEmpty
        }
        func press() {
            let source = CGEventSource(stateID: .privateState)
            for keyDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: 36, keyDown: keyDown)
                event?.flags = []
                event?.post(tap: .cghidEventTap)
            }
        }
        func attempt(_ triesLeft: Int) {
            if modifiersDown() && triesLeft > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { attempt(triesLeft - 1) }
            } else {
                press()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { attempt(40) }
    }

    /// Copies every item and type on the clipboard, so images and files survive too.
    private static func snapshot(of board: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (board.pasteboardItems ?? []).map { item in
            var types: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types { if let data = item.data(forType: type) { types[type] = data } }
            return types
        }
    }

    private static func restore(_ saved: [[NSPasteboard.PasteboardType: Data]], to board: NSPasteboard) {
        board.clearContents()
        guard !saved.isEmpty else { return }
        let items = saved.map { types -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        }
        board.writeObjects(items)
    }
}
