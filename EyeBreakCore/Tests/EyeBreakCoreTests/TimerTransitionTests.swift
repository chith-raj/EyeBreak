import XCTest
@testable import EyeBreakCore

/// Phase-transition sequences and their boundaries.
final class TimerTransitionTests: XCTestCase {
    private var clock: ManualClock!
    private var engine: TimerEngine!
    private var log: [TimerTransition]!

    override func setUp() {
        super.setUp()
        clock = ManualClock()
        engine = makeEngine(clock: clock)
        log = []
        engine.start()
    }

    /// Advances in 1-second ticks (like the app's ticker) and records transitions.
    private func run(seconds: Int) {
        for _ in 0..<seconds {
            clock.advance(by: 1)
            if let transition = engine.tick() { log.append(transition) }
        }
    }

    private var reasons: [TimerTransition.Reason] { log.map(\.reason) }

    // MARK: Required sequences

    func testWorkToRest() {
        run(seconds: 1200)
        XCTAssertEqual(log, [TimerTransition(from: .working, to: .resting, reason: .workCompleted, date: clock.now)])
        XCTAssertEqual(engine.phase, .resting)
    }

    func testRestToWork() {
        run(seconds: 1200 + 20)
        XCTAssertEqual(reasons, [.workCompleted, .breakCompleted])
        XCTAssertEqual(log.last?.from, .resting)
        XCTAssertEqual(log.last?.to, .working)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testWorkPausedWork() {
        run(seconds: 500)
        engine.pause()
        run(seconds: 5000)
        XCTAssertTrue(log.isEmpty, "nothing elapses while paused")
        XCTAssertEqual(engine.phase, .working)
        engine.resume()
        run(seconds: 699)
        XCTAssertTrue(log.isEmpty)
        run(seconds: 1)
        XCTAssertEqual(reasons, [.workCompleted])
    }

    func testRestPausedRest() {
        run(seconds: 1205)
        engine.pause()
        run(seconds: 300)
        XCTAssertEqual(reasons, [.workCompleted])
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remainingSeconds, 15)
        engine.resume()
        run(seconds: 14)
        XCTAssertEqual(engine.phase, .resting)
        run(seconds: 1)
        XCTAssertEqual(reasons, [.workCompleted, .breakCompleted])
    }

    func testRestToWorkThroughSkip() {
        run(seconds: 1203)
        if let skip = engine.skipBreak() { log.append(skip) }
        XCTAssertEqual(reasons, [.workCompleted, .breakSkipped])
        XCTAssertEqual(engine.phase, .working)
        run(seconds: 30)
        XCTAssertEqual(reasons, [.workCompleted, .breakSkipped], "no stray break completion after a skip")
    }

    func testFullCycleRepeats() {
        run(seconds: 3 * (1200 + 20))
        XCTAssertEqual(reasons, [.workCompleted, .breakCompleted,
                                 .workCompleted, .breakCompleted,
                                 .workCompleted, .breakCompleted])
    }

    // MARK: Boundaries and duplicates

    func testTickJustBeforeDeadlineDoesNotTransition() {
        clock.advance(by: work - 0.001)
        XCTAssertNil(engine.tick())
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(Countdown.displaySeconds(engine.remainingSeconds), 1)
    }

    func testTickExactlyAtDeadlineTransitions() {
        clock.advance(by: work)
        XCTAssertEqual(engine.tick()?.reason, .workCompleted)
    }

    func testDuplicateTicksAtSameInstantTransitionOnce() {
        clock.advance(by: work)
        let results = (0..<10).compactMap { _ in engine.tick() }
        XCTAssertEqual(results.count, 1)
    }

    func testDuplicateBreakEndTicksTransitionOnce() {
        clock.advance(by: work)
        engine.tick()
        clock.advance(by: rest + 3)
        let results = (0..<5).compactMap { _ in engine.tick() }
        XCTAssertEqual(results.map(\.reason), [.breakCompleted])
    }

    func testRepeatedSkipOnlyTransitionsOnce() {
        clock.advance(by: work)
        engine.tick()
        XCTAssertNotNil(engine.skipBreak())
        XCTAssertNil(engine.skipBreak())
        XCTAssertNil(engine.skipBreak())
    }

    func testRepeatedPauseResumeKeepsSinglePhase() {
        clock.advance(by: 100)
        for _ in 0..<5 {
            XCTAssertNil(engine.pause())
            XCTAssertNil(engine.pause())
            XCTAssertNil(engine.resume())
            XCTAssertNil(engine.resume())
        }
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remainingSeconds, work - 100)
    }

    func testOnlyWorkCompletionIsANotifyingReason() {
        run(seconds: 1200 + 20)
        engine.tick()
        let notifying = log.filter { $0.reason == .workCompleted }
        XCTAssertEqual(notifying.count, 1)
        XCTAssertTrue(log.allSatisfy { ($0.reason == .workCompleted) == ($0.to == .resting) })
    }
}
