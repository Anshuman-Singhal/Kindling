import XCTest
@testable import KindlingCore

final class HotkeyMachineTests: XCTestCase {
    private func run(_ script: [(HotkeyMachine.Event, Double)]) -> [HotkeyMachine.Action] {
        var machine = HotkeyMachine()
        return script.flatMap { machine.handle($0.0, at: $0.1) }
    }

    // MARK: Main flows

    func testHoldToTalkFinishesOnRelease() {
        XCTAssertEqual(run([(.chordDown, 0), (.tick, 0.3), (.chordUp, 2.0)]),
                       [.startRecording, .finishRecording])
    }

    func testLongHoldWithoutTicksStillFinishes() {
        XCTAssertEqual(run([(.chordDown, 0), (.chordUp, 1.5)]),
                       [.startRecording, .finishRecording])
    }

    func testDoubleTapStartsToggleAndNextTapFinishes() {
        XCTAssertEqual(run([
            (.chordDown, 0), (.chordUp, 0.1),     // tap 1
            (.chordDown, 0.25), (.chordUp, 0.35), // tap 2: toggle on
            (.tick, 5.0),
            (.chordDown, 9.0), (.chordUp, 9.1),   // tap 3: finish
        ]), [.startRecording, .finishRecording])
    }

    func testSingleShortTapIsThrownAway() {
        XCTAssertEqual(run([(.chordDown, 0), (.chordUp, 0.1), (.tick, 0.6)]),
                       [.startRecording, .cancelRecording])
    }

    func testSlowSecondTapStartsFreshPress() {
        XCTAssertEqual(run([(.chordDown, 0), (.chordUp, 0.1), (.chordDown, 0.9), (.chordUp, 2.0)]),
                       [.startRecording, .cancelRecording, .startRecording, .finishRecording])
    }

    func testEscapeCancelsHold() {
        XCTAssertEqual(run([(.chordDown, 0), (.tick, 0.3), (.escape, 1.0), (.chordUp, 1.2)]),
                       [.startRecording, .cancelRecording])
    }

    func testEscapeCancelsToggleMode() {
        XCTAssertEqual(run([(.chordDown, 0), (.chordUp, 0.1), (.chordDown, 0.2), (.chordUp, 0.3), (.escape, 3)]),
                       [.startRecording, .cancelRecording])
    }

    func testShortcutWithChordIsThrownAway() {
        XCTAssertEqual(run([(.chordDown, 0), (.otherKey, 0.1), (.chordUp, 0.2)]),
                       [.startRecording, .cancelRecording])
    }

    func testTypingDuringHoldDoesNotStopIt() {
        XCTAssertEqual(run([(.chordDown, 0), (.tick, 0.3), (.otherKey, 0.8), (.chordUp, 2)]),
                       [.startRecording, .finishRecording])
    }

    // MARK: Exhaustive checker

    func testCheckerFindsNoProblemsInRealRules() {
        let report = HotkeyChecker.check()
        XCTAssertTrue(report.isClean, report.problems.joined(separator: "\n"))
        XCTAssertGreaterThan(report.statesVisited, 10, "checker should explore many states")
    }

    func testCheckerCatchesPlantedBugEscapeForgetsToCancel() {
        // Planted bug: Escape during hold-to-talk forgets to cancel the recording.
        let buggy: HotkeyChecker.Transition = { state, event, now, timing in
            if state == .holding && event == .escape { return (.waitingForRelease, []) }
            return HotkeyMachine.transition(state, event, now, timing)
        }
        let report = HotkeyChecker.check(transition: buggy)
        XCTAssertFalse(report.isClean, "the checker must catch the planted bug")
    }

    func testCheckerCatchesPlantedBugStuckToggle() {
        // Planted bug: toggle mode ignores the stopping tap, so it can never end.
        let buggy: HotkeyChecker.Transition = { state, event, now, timing in
            if state == .latched && (event == .chordDown || event == .escape) { return (.latched, []) }
            return HotkeyMachine.transition(state, event, now, timing)
        }
        let report = HotkeyChecker.check(transition: buggy)
        XCTAssertFalse(report.isClean, "the checker must catch a recording that can never stop")
    }
}
