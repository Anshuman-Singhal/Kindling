import AppKit
import ApplicationServices
import Carbon.HIToolbox
import KindlingCore

/// Reads the words around you for Screen Words: the text field you're typing
/// in and the visible text of its window. Uses the Accessibility access
/// Kindling already has. Keeps nothing: the words live in memory for one
/// dictation. Never reads password fields, secure input, or password managers.
enum ScreenReader {
    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: "screenWords") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "screenWords") }
    }

    /// How long reading may take. It runs while you talk, so it never slows you down.
    private static let budget: TimeInterval = 0.3
    private static let maxElements = 2500

    /// The text around you, or nothing if this isn't a place to read.
    /// Call off the main thread.
    static func readText(frontApp bundleID: String?, pid: pid_t?) -> String {
        guard isOn, AXIsProcessTrusted(), !ScreenWords.skips(bundleID: bundleID),
              !IsSecureEventInputEnabled(), let pid else { return "" }
        let deadline = Date().addingTimeInterval(budget)
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        // Chromium and Electron apps (Chrome, Slack, VS Code, Cursor) only share
        // their text with assistive apps that ask for it.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        var pieces: [String] = []
        var total = 0

        // The field you're typing in: the text just before and after the cursor.
        if let focused = element(app, kAXFocusedUIElementAttribute) {
            if isSecure(focused) { return "" }
            if let value = string(focused, kAXValueAttribute) {
                let around = textAroundCursor(value, in: focused)
                pieces.append(around)
                total += around.count
            }
        }

        // The rest of the window, breadth first, until the budget runs out.
        if let window = element(app, kAXFocusedWindowAttribute) {
            var queue = [window]
            var seen = 0
            while !queue.isEmpty, seen < maxElements, total < ScreenWords.maxCharacters, Date() < deadline {
                let node = queue.removeFirst()
                seen += 1
                if isSecure(node) { continue }
                let role = string(node, kAXRoleAttribute) ?? ""
                if role == kAXStaticTextRole || role == kAXTextAreaRole || role == kAXTextFieldRole || role == "AXHeading" || role == "AXLink" {
                    for attribute in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute] {
                        if let text = string(node, attribute), !text.isEmpty {
                            let piece = String(text.prefix(ScreenWords.maxCharacters - total))
                            pieces.append(piece)
                            total += piece.count
                            break
                        }
                    }
                }
                if let children = elements(node, kAXChildrenAttribute) { queue.append(contentsOf: children) }
            }
        }
        return pieces.joined(separator: "\n")
    }

    private static func textAroundCursor(_ value: String, in field: AXUIElement) -> String {
        var rangeValue: CFTypeRef?
        var range = CFRange(location: value.utf16.count, length: 0)
        if AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
           let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID() {
            AXValueGetValue(rangeValue as! AXValue, .cfRange, &range)
        }
        let utf16 = Array(value.utf16)
        let cursor = max(0, min(range.location, utf16.count))
        let start = max(0, cursor - 8000), end = min(utf16.count, cursor + 2000)
        return String(decoding: utf16[start..<end], as: UTF16.self)
    }

    private static func isSecure(_ element: AXUIElement) -> Bool {
        let role = string(element, kAXRoleAttribute)
        let subrole = string(element, kAXSubroleAttribute)
        return role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let array = value as? [AXUIElement] else { return nil }
        return array
    }

    /// Everyday words, from Kindling's own list and the Mac's dictionary. Main thread only.
    @MainActor
    static func isCommon(_ word: String) -> Bool {
        if CommonWords.contains(word) { return true }
        let lower = word.lowercased()
        guard lower.count >= 2 else { return true }
        let checker = NSSpellChecker.shared
        let miss = checker.checkSpelling(of: lower, startingAt: 0, language: "en", wrap: false,
                                         inSpellDocumentWithTag: 0, wordCount: nil)
        return miss.location == NSNotFound
    }

    /// Screen words worth keeping, with names that are really everyday words removed.
    @MainActor
    static func terms(from text: String) -> [String] {
        ScreenWords.harvest(text).filter { term in
            // Code words and acronyms stay; a capitalized everyday word ("Thanks") goes.
            ScreenWords.isCode(term) || ScreenWords.isAcronym(term) || !isCommon(term)
        }
    }
}
