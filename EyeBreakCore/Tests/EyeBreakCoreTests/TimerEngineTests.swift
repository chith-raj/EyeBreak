import XCTest
@testable import EyeBreakCore

final class TimerEngineTests: XCTestCase {
    private var clock: ManualClock!
    private var engine: TimerEngine!

    override func setUp() {
        super.setUp()
        clock = ManualClock()
        engine = makeEngine(clock: clock)
    }

    // MARK: Initial state

    func testInitialStateIsIdleWorkingAtFullDuration() {
        XCTAssertEqual(engine.phase, .working)
        XCTAssertFalse(engine.isRunning)
        XCTAssertNil(engine.state.deadline)
        XCTAssertEqual(engine.remainingSeconds, 1200)
        XCTAssertTrue(engine.isIdle)
        XCTAssertFalse(engine.isAway)
    }

    func testDefaultDurationsAreTwentyMinutesAndTwentySeconds() {
        XCTAssertEqual(TimerConfiguration.standard.workDuration, 1200)
        XCTAssertEqual(TimerConfiguration.standard.breakDuration, 20)
    }

    func testIdleTimeDoesNotElapse() {
        clock.advance(by: 5000)
        XCTAssertNil(engine.tick())
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    // MARK: Start

    func testStartBeginsRunningWorkInterval() {
        XCTAssertNil(engine.start(), "already in the working phase: no phase change")
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.state.deadline, clock.now.addingTimeInterval(work))
        XCTAssertEqual(engine.remainingSeconds, work)
        XCTAssertFalse(engine.isIdle)
    }

    func testRepeatedStartDoesNotResetRunningInterval() {
        engine.start()
        let deadline = engine.state.deadline
        clock.advance(by: 300)
        engine.start()
        engine.start()
        XCTAssertEqual(engine.state.deadline, deadline)
        XCTAssertEqual(engine.remainingSeconds, work - 300)
    }

    func testRemainingTimeIsDerivedFromDeadline() {
        engine.start()
        clock.advance(by: 90.5)
        XCTAssertEqual(engine.remainingSeconds, work - 90.5, accuracy: 1e-9)
    }

    func testIrregularTicksDoNotDrift() {
        engine.start()
        // Late, early, bunched-up and skipped callbacks.
        for step in [1.0, 0.3, 2.7, 0.01, 5.0, 0.99, 13.0, 1.0] {
            clock.advance(by: step)
            engine.tick()
        }
        XCTAssertEqual(engine.remainingSeconds, work - 24.0, accuracy: 1e-9)
    }

    // MARK: Pause / resume

    func testPauseFreezesRemainingTime() {
        engine.start()
        clock.advance(by: 100)
        XCTAssertNil(engine.pause())
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remainingSeconds, work - 100)

        clock.advance(by: 10_000)
        engine.tick()
        XCTAssertEqual(engine.remainingSeconds, work - 100, "paused time must not elapse")
        XCTAssertEqual(engine.phase, .working)
    }

    func testPauseWhenNotRunningIsNoOp() {
        engine.start()
        clock.advance(by: 100)
        engine.pause()
        let paused = engine.state
        clock.advance(by: 50)
        engine.pause()
        XCTAssertEqual(engine.state, paused)
    }

    func testResumeContinuesFromRemainingTime() {
        engine.start()
        clock.advance(by: 100)
        engine.pause()
        clock.advance(by: 3600)
        XCTAssertNil(engine.resume())
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.state.deadline, clock.now.addingTimeInterval(work - 100))
        clock.advance(by: 50)
        XCTAssertEqual(engine.remainingSeconds, work - 150)
    }

    func testResumeWhileRunningIsNoOp() {
        engine.start()
        let deadline = engine.state.deadline
        clock.advance(by: 10)
        engine.resume()
        XCTAssertEqual(engine.state.deadline, deadline)
    }

    func testResumeFromIdleStartsTheFirstWorkInterval() {
        engine.resume()
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testPauseAfterUnprocessedExpirySettlesThePhaseFirst() {
        engine.start()
        clock.advance(by: work + 3) // deadline passed, no tick yet
        let transition = engine.pause()
        XCTAssertEqual(transition?.reason, .workCompleted)
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, rest, "break starts from the moment it was noticed")
    }

    // MARK: Restart

    func testRestartDuringWorkBeginsFreshInterval() {
        engine.start()
        clock.advance(by: 700)
        XCTAssertNil(engine.restart())
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testRestartWhilePausedBeginsFreshRunningInterval() {
        engine.start()
        clock.advance(by: 700)
        engine.pause()
        engine.restart()
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testRestartDuringBreakReturnsToWork() {
        engine.start()
        clock.advance(by: work)
        engine.tick()
        let transition = engine.restart()
        XCTAssertEqual(transition?.from, .resting)
        XCTAssertEqual(transition?.to, .working)
        XCTAssertEqual(transition?.reason, .restarted)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    // MARK: Completion

    func testWorkCompletionStartsBreak() {
        engine.start()
        clock.advance(by: work)
        let transition = engine.tick()
        XCTAssertEqual(transition?.reason, .workCompleted)
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, rest)
    }

    func testBreakCompletionStartsFreshWorkInterval() {
        engine.start()
        clock.advance(by: work)
        engine.tick()
        clock.advance(by: rest)
        let transition = engine.tick()
        XCTAssertEqual(transition?.reason, .breakCompleted)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testCompletePhaseEndsCurrentPhaseImmediately() {
        engine.start()
        clock.advance(by: 10)
        let transition = engine.completePhase()
        XCTAssertEqual(transition.from, .working)
        XCTAssertEqual(transition.to, .resting)
        XCTAssertEqual(transition.date, clock.now)
        XCTAssertEqual(engine.remainingSeconds, rest)
    }

    // MARK: Skip

    func testSkipBreakStartsFreshWorkInterval() {
        engine.start()
        clock.advance(by: work)
        engine.tick()
        clock.advance(by: 5)
        let transition = engine.skipBreak()
        XCTAssertEqual(transition?.reason, .breakSkipped)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testSkipBreakDuringWorkIsNoOp() {
        engine.start()
        clock.advance(by: 30)
        let before = engine.state
        XCTAssertNil(engine.skipBreak())
        XCTAssertEqual(engine.state, before)
    }

    func testSkipBreakWhilePausedInBreakStartsRunningWork() {
        engine.start()
        clock.advance(by: work)
        engine.tick()
        engine.pause()
        XCTAssertEqual(engine.skipBreak()?.reason, .breakSkipped)
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.phase, .working)
    }

    // MARK: Break pause / resume

    func testPauseDuringBreakPreservesPhaseAndRemaining() {
        engine.start()
        clock.advance(by: work)
        engine.tick()
        clock.advance(by: 8)
        engine.pause()
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, 12)
        clock.advance(by: 600)
        XCTAssertNil(engine.tick())
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remainingSeconds, 12)
    }

    func testResumeDuringBreakContinuesBreak() {
        engine.start()
        clock.advance(by: work)
        engine.tick()
        clock.advance(by: 8)
        engine.pause()
        clock.advance(by: 600)
        engine.resume()
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, 12)
        clock.advance(by: 12)
        XCTAssertEqual(engine.tick()?.reason, .breakCompleted)
    }

    // MARK: Deadline expiration

    func testVeryLateTickCompletesOnceAndSchedulesFromNow() {
        engine.start()
        clock.advance(by: work + 5 * 60) // ticker starved for 5 minutes
        let transition = engine.tick()
        XCTAssertEqual(transition?.reason, .workCompleted)
        XCTAssertEqual(engine.phase, .resting, "no cascade through several phases")
        XCTAssertEqual(engine.remainingSeconds, rest, "the break is a full 20 s from when it was noticed")
        XCTAssertNil(engine.tick())
    }

    func testRemainingNeverNegative() {
        engine.start()
        clock.advance(by: work + 42)
        XCTAssertEqual(engine.remainingSeconds, 0)
    }

    func testBackwardClockJumpIsClampedToFullPhase() {
        engine.start()
        clock.advance(by: 600)
        clock.advance(by: -3600) // user set the clock back an hour
        XCTAssertNil(engine.tick())
        XCTAssertEqual(engine.remainingSeconds, work, "never more than one full interval")
    }

    func testSmallBackwardClockAdjustmentIsLeftAlone() {
        engine.start()
        clock.advance(by: 600)
        clock.advance(by: -1) // NTP-sized correction
        engine.tick()
        XCTAssertEqual(engine.remainingSeconds, work - 599)
    }
}
