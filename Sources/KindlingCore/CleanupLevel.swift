import Foundation

/// The Light / Thorough choice. New installs start on Thorough; people who
/// already use Kindling keep what they had.
public enum CleanupLevel {
    public static let key = "cleanupLevel"
    public static let light = "light"
    public static let thorough = "thorough"

    /// What a fresh install starts on.
    public static let newInstallDefault = thorough

    /// The level to save at launch, or nil to leave the saved choice alone.
    /// Someone who finished setup before this change never picked a level and
    /// was on Light, so they stay on Light instead of switching under them.
    public static func valueToSave(saved: String?, setupDone: Bool) -> String? {
        guard saved == nil else { return nil }
        return setupDone ? light : newInstallDefault
    }

    public static func isThorough(_ saved: String?) -> Bool { saved == thorough }
}

/// Real dictations with the text they should become. Tests check that the safety
/// check accepts each answer; `Kindling --cleanup-check` runs them through Apple's model.
public enum CleanupSamples {
    public struct Sample: Sendable {
        public let name: String
        public let said: String
        public let expected: String

        public init(name: String, said: String, expected: String) {
            self.name = name
            self.said = said
            self.expected = expected
        }
    }

    public static let thorough: [Sample] = [
        Sample(name: "Inline correction and false starts",
               said: "We just switched to Opus 5.6, so make sure switching models doesn't affect our workflow we have perfected here. I worked with Duet and made some changes and started to what the Karman Council found and discovered and decided, or proposed actually, I should do. And so I did some of that. Can you take a look and see what the current state of progress is? Is there anything I really have left? What are some open loops? I know we just ended up closing a lot of loops. So, where just where are we right now?",
               expected: "We just switched to Opus 5.6, so make sure switching models doesn't affect the workflow we've perfected here. I worked with Duet, made some changes, and started what the Karman Council found, discovered and proposed I should do. I did some of that. Can you take a look and see what the current state of progress is? Is there anything I have left? What are some open loops? I know we just closed a lot of loops. So where are we right now?"),
        Sample(name: "No wait correction",
               said: "Can you send the deck to Priya by Thursday, no wait, by Wednesday, and cc Sam on it.",
               expected: "Can you send the deck to Priya by Wednesday and cc Sam on it?"),
        Sample(name: "Repeats and stumbles",
               said: "I think we should we should move the launch to, um, to the next sprint because the the API isn't ready yet.",
               expected: "I think we should move the launch to the next sprint because the API isn't ready yet."),
        Sample(name: "Mid-sentence swap",
               said: "So the main issue is that the login page, or the signup page actually, is loading really slowly on mobile.",
               expected: "The main issue is that the signup page is loading really slowly on mobile."),
        Sample(name: "Spoken correction",
               said: "let's meet Monday, actually make it Tuesday",
               expected: "Let's meet Tuesday."),
    ]
}
