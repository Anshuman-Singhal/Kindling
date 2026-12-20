import Foundation

/// Decides when to start, finish or throw away a recording from presses of the
/// dictation chord (Fn + left Control).
///
/// - Hold the chord: recording starts at once and is finished when you let go.
/// - Double-tap the chord: recording stays on until you tap it once more.
/// - A single short tap with no second tap: the recording is thrown away.
/// - Escape: throws the recording away.
/// - Another key while the chord is first held (a normal shortcut): thrown away.
///
/// Recording starts on the very first press so the first word is never lost.
/// The machine is pure: feed it events with timestamps, it returns actions.
public struct HotkeyMachine: Sendable {
    public struct Timing: Sendable, Equatable {
        /// Held at least this long counts as hold-to-talk.
        public var holdThreshold: Double
        /// A second press within this time after a short tap starts toggle mode.
        public var doubleTapWindow: Double

        public init(holdThreshold: Double = 0.25, doubleTapWindow: Double = 0.35) {
            self.holdThreshold = holdThreshold
            self.doubleTapWindow = doubleTapWindow
        }
    }

    public enum Event: Sendable, Equatable, Hashable {
        case chordDown
        case chordUp
        /// Any other key pressed (not Escape).
        case otherKey
        case escape
        /// Time passing with no key change. The app sends these on a short timer.
        case tick
    }

    public enum Action: Sendable, Equatable, Hashable {
        case startRecording
        case finishRecording
        case cancelRecording
    }

    public enum State: Sendable, Equatable, Hashable {
        case idle
        /// First press is down; not yet sure if it is a hold or a tap.
        case pressed(since: Double)
        /// Hold-to-talk: recording until the chord is released.
        case holding
        /// A short tap ended; waiting to see if a second tap comes.
        case tapped(releasedAt: Double)
        /// Second press of a double-tap is still down.
        case latchPressed
        /// Toggle mode: recording until the next tap.
        case latched
        /// Recording is over; waiting for the chord to be released.
        case waitingForRelease

        /// Whether a recording is in progress in this state.
        public var isRecording: Bool {
            switch self {
            case .pressed, .holding, .tapped, .latchPressed, .latched: return true
            case .idle, .waitingForRelease: return false
            }
        }

        /// The same state with its timestamps moved by `delta`. Used by the checker.
        public func shifted(by delta: Double) -> State {
            switch self {
            case .pressed(let t): return .pressed(since: t + delta)
            case .tapped(let t): return .tapped(releasedAt: t + delta)
            default: return self
            }
        }
    }

    public let timing: Timing
    public private(set) var state: State = .idle

    public init(timing: Timing = Timing()) {
        self.timing = timing
    }

    /// Feeds one event at time `now` (seconds) and returns what to do.
    public mutating func handle(_ event: Event, at now: Double) -> [Action] {
        let (next, actions) = HotkeyMachine.transition(state, event, now, timing)
        state = next
        return actions
    }

    /// The whole rule set as one pure function.
    public static func transition(_ state: State, _ event: Event, _ now: Double, _ timing: Timing) -> (State, [Action]) {
        switch (state, event) {

        case (.idle, .chordDown):
            return (.pressed(since: now), [.startRecording])
        case (.idle, _):
            return (.idle, [])

        case (.pressed(let since), .chordUp):
            if now - since < timing.holdThreshold {
                return (.tapped(releasedAt: now), [])
            }
            return (.idle, [.finishRecording])
        case (.pressed(let since), .tick):
            return now - since >= timing.holdThreshold ? (.holding, []) : (state, [])
        case (.pressed, .otherKey), (.pressed, .escape):
            return (.waitingForRelease, [.cancelRecording])
        case (.pressed, .chordDown):
            return (state, [])

        case (.holding, .chordUp):
            return (.idle, [.finishRecording])
        case (.holding, .escape):
            return (.waitingForRelease, [.cancelRecording])
        case (.holding, _):
            return (.holding, [])

        case (.tapped(let releasedAt), .chordDown):
            if now - releasedAt <= timing.doubleTapWindow {
                return (.latchPressed, [])
            }
            // Too late for a double-tap: drop the old tap, treat this as a fresh press.
            return (.pressed(since: now), [.cancelRecording, .startRecording])
        case (.tapped(let releasedAt), .tick):
            return now - releasedAt > timing.doubleTapWindow ? (.idle, [.cancelRecording]) : (state, [])
        case (.tapped, .escape), (.tapped, .otherKey):
            return (.idle, [.cancelRecording])
        case (.tapped, .chordUp):
            return (state, [])

        case (.latchPressed, .chordUp):
            return (.latched, [])
        case (.latchPressed, .escape):
            return (.waitingForRelease, [.cancelRecording])
        case (.latchPressed, _):
            return (.latchPressed, [])

        case (.latched, .chordDown):
            return (.waitingForRelease, [.finishRecording])
        case (.latched, .escape):
            return (.idle, [.cancelRecording])
        case (.latched, _):
            return (.latched, [])

        case (.waitingForRelease, .chordUp):
            return (.idle, [])
        case (.waitingForRelease, _):
            return (.waitingForRelease, [])
        }
    }
}
