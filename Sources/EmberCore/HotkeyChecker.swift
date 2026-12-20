import Foundation

/// Walks every reachable state of a hotkey rule set and checks that recordings
/// are always started and ended correctly. Used by the tests, and it can check
/// any transition function, including a deliberately broken one.
public enum HotkeyChecker {
    public typealias Transition = (HotkeyMachine.State, HotkeyMachine.Event, Double, HotkeyMachine.Timing)
        -> (HotkeyMachine.State, [HotkeyMachine.Action])

    public struct Report: Sendable {
        public var statesVisited: Int
        public var problems: [String]
        public var isClean: Bool { problems.isEmpty }
    }

    /// Time steps the checker tries between events, in seconds.
    static let steps: [Double] = [0.05, 0.1, 0.2, 0.3, 0.4, 0.6, 1.0]
    /// Timestamps older than this no longer matter, so they are clamped.
    static let horizon: Double = 2.0

    struct Node: Hashable {
        let state: HotkeyMachine.State
        let recording: Bool
    }

    /// Rebases a state so "now" is 0, rounds and clamps old timestamps,
    /// which keeps the state space finite.
    static func normalize(_ state: HotkeyMachine.State, now: Double) -> HotkeyMachine.State {
        func fix(_ t: Double) -> Double {
            let age = max(t - now, -horizon)
            return (age * 100).rounded() / 100
        }
        switch state {
        case .pressed(let t): return .pressed(since: fix(t))
        case .tapped(let t): return .tapped(releasedAt: fix(t))
        default: return state
        }
    }

    public static func check(
        timing: HotkeyMachine.Timing = .init(),
        transition: Transition = HotkeyMachine.transition
    ) -> Report {
        let events: [HotkeyMachine.Event] = [.chordDown, .chordUp, .otherKey, .escape, .tick]
        var problems: [String] = []
        var seen: Set<Node> = []
        var edges: [Node: Set<Node>] = [:]
        var queue: [Node] = [Node(state: .idle, recording: false)]
        seen.insert(queue[0])

        func note(_ message: String) {
            if problems.count < 20 && !problems.contains(message) { problems.append(message) }
        }

        while let node = queue.popLast() {
            for event in events {
                for dt in steps {
                    let (next, actions) = transition(node.state, event, dt, timing)
                    var recording = node.recording
                    for action in actions {
                        switch action {
                        case .startRecording:
                            if recording { note("started a second recording on top of one already running: \(node.state) + \(event)") }
                            recording = true
                        case .finishRecording, .cancelRecording:
                            if !recording { note("ended a recording that was not running: \(node.state) + \(event)") }
                            recording = false
                        }
                    }
                    if recording != next.isRecording {
                        note("recording is \(recording ? "on" : "off") but state \(next) says otherwise, after \(node.state) + \(event)")
                    }
                    let child = Node(state: normalize(next, now: dt), recording: recording)
                    edges[node, default: []].insert(child)
                    if seen.insert(child).inserted { queue.append(child) }
                }
            }
        }

        // Every state must be able to get back to idle with nothing recording.
        let home = Node(state: .idle, recording: false)
        var canReachHome: Set<Node> = [home]
        var changed = true
        while changed {
            changed = false
            for node in seen where !canReachHome.contains(node) {
                if let next = edges[node], !next.isDisjoint(with: canReachHome) {
                    canReachHome.insert(node)
                    changed = true
                }
            }
        }
        for node in seen where !canReachHome.contains(node) {
            note("stuck: \(node.state) can never get back to idle")
        }

        return Report(statesVisited: seen.count, problems: problems)
    }
}
