import Foundation

/// Light formatting that matches the app you're typing in. Only small,
/// predictable touches: your words are never changed, only how they end
/// and start.
public enum AppContext: String, Sendable {
    case terminal, code, chat, other

    /// Which kind of app this is, from its bundle identifier.
    public static func kind(bundleID: String?) -> AppContext {
        guard let id = bundleID?.lowercased() else { return .other }
        if terminals.contains(id) { return .terminal }
        if codeEditors.contains(id) || id.hasPrefix("com.jetbrains.") || id.hasPrefix("com.sublimetext.") { return .code }
        if chatApps.contains(id) { return .chat }
        return .other
    }

    static let terminals: Set<String> = [
        "com.apple.terminal", "com.googlecode.iterm2", "dev.warp.warp-stable", "com.mitchellh.ghostty",
        "io.alacritty", "net.kovidgoyal.kitty", "co.zeit.hyper", "com.github.wez.wezterm",
    ]
    static let codeEditors: Set<String> = [
        "com.microsoft.vscode", "com.microsoft.vscodeinsiders", "com.todesktop.230313mzl4w4u92", // Cursor
        "dev.zed.zed", "com.apple.dt.xcode", "com.panic.nova", "com.vscodium", "com.exafunction.windsurf",
    ]
    static let chatApps: Set<String> = [
        "com.apple.mobilesms", "com.tinyspeck.slackmacgap", "com.hnc.discord", "net.whatsapp.whatsapp",
        "desktop.whatsapp", "ru.keepcoder.telegram", "org.telegram.desktop", "com.facebook.archon",
        "com.microsoft.teams2", "com.microsoft.teams", "org.whispersystems.signal-desktop",
    ]

    /// A short note for Smart Cleanup about where the text is going.
    public var promptNote: String? {
        switch self {
        case .terminal: return "The text is going into a terminal."
        case .code: return "The text is going into a code editor. Keep code terms, names and symbols exactly as said."
        case .chat: return "The text is a chat message. Keep it casual."
        case .other: return nil
        }
    }

    /// Adjusts finished text for this kind of app.
    /// - Terminal: no capital first letter and no closing period, like a command.
    /// - Chat: no closing period, like people text. Periods between sentences stay,
    ///   so a longer message (from hold or double-tap alike) reads the same way.
    /// - Code editor: no closing period on a short phrase (a name, a search, a command).
    /// In terminals and code editors, anything longer, or with more than one sentence, is left alone.
    public func adapt(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains("\n") else { return text }
        let oneSentence = !t.dropLast().contains { ".!?".contains($0) }
        let words = t.split(separator: " ").count
        switch self {
        case .terminal:
            var out = oneSentence ? Self.dropFinalPeriod(t) : t
            if let first = out.first, first.isUppercase, !Self.startsWithAcronym(out) {
                out = first.lowercased() + out.dropFirst()
            }
            return out
        case .chat:
            return Self.dropFinalPeriod(t)
        case .code:
            return oneSentence && words <= 8 ? Self.dropFinalPeriod(t) : t
        case .other:
            return text
        }
    }

    static func dropFinalPeriod(_ t: String) -> String {
        t.hasSuffix(".") && !t.hasSuffix("...") ? String(t.dropLast()) : t
    }

    /// "I", "API", "URL" and the like stay capitalized.
    static func startsWithAcronym(_ t: String) -> Bool {
        let first = t.prefix { $0.isLetter }
        return first == "I" || (first.count >= 2 && first.allSatisfy(\.isUppercase))
    }
}
