/// Basic facts about the app, kept in one place.
public enum AppInfo {
    public static let name = "Kindling"
    /// The flame that lives in the menu bar. Your words are its kindling.
    public static let petName = "Ember"
    public static let version = "1.1.5"
}

/// What Ember is doing right now. The menu bar icon and the pet react to this.
public enum EmberState: Equatable, Sendable {
    case preparing
    case idle
    case listening
    case transcribing

    public var menuTitle: String {
        switch self {
        case .preparing: return "Getting ready (first run downloads the speech model)…"
        case .idle: return "Ember is resting"
        case .listening: return "Listening…"
        case .transcribing: return "Writing…"
        }
    }
}
