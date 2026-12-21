import Foundation

/// Which keys start dictation. On a Mac keyboard it's Fn + left Control. On a
/// Windows keyboard, the two keys in the same bottom-left spot are Ctrl and the
/// Windows key, which macOS reads as left Control + left Command.
public enum HotkeyChord: String, CaseIterable, Sendable {
    case either
    case mac
    case windows

    public static let defaultsKey = "hotkeyChord"

    public init(stored: String?) {
        self = stored.flatMap(HotkeyChord.init(rawValue:)) ?? .either
    }

    public var title: String {
        switch self {
        case .either: return "Either keyboard"
        case .mac: return "Mac keyboard: fn + control"
        case .windows: return "Windows keyboard: ctrl + windows key"
        }
    }

    /// True when the keys held down make up the dictation chord.
    public func isDown(fn: Bool, leftControl: Bool, leftCommand: Bool) -> Bool {
        guard leftControl else { return false }
        switch self {
        case .mac: return fn
        case .windows: return leftCommand
        case .either: return fn || leftCommand
        }
    }
}
