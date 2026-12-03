import XCTest
@testable import EyeBreakCore

final class SleepWakeTests: XCTestCase {
    private var clock: ManualClock!
    private var engine: TimerEngine!

    override func setUp() {
        super.setUp()
        clock = ManualClock()
        engine = makeEngine(clock: clock)
        engine.start()
    }

    func testShortSleepContinuesFromDeadline() {
        clock.advance(by: 100)
        engine.systemWillSleep()
        clock.advance(by: 10)
        XCTAssertNil(engine.systemDidWake())
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remainingSeconds, work - 110)
    }

    func testLongSleepDuringWorkStartsFreshWorkWithoutBreak() {
        clock.advance(by: 1000)
        engine.systemWillSleep()
        clock.advance(by: 3600)
        XCTAssertNil(engine.systemDidWake(), "working → working is not a phase change")
        XCTAssertEqual(engine.phase, .working)
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testSleepExactlyOneBreakLongCountsAsRest() {
        clock.advance(by: 1000)
        engine.systemWillSleep()
        clock.advance(by: rest)
        engine.systemDidWake()
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testLongSleepDuringBreakEndsBreak() {
        clock.advance(by: work)
        engine.tick()
        engine.systemWillSleep()
        clock.advance(by: 300)
        let transition = engine.systemDidWake()
        XCTAssertEqual(transition?.reason, .restedWhileAway)
        XCTAssertEqual(transition?.to, .working)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testShortSleepAcrossDeadlineTransitionsNormally() {
        clock.advance(by: work - 5)
        engine.systemWillSleep()
        clock.advance(by: 10)
        XCTAssertEqual(engine.systemDidWake()?.reason, .workCompleted)
        XCTAssertEqual(engine.phase, .resting)
    }

    func testTicksAreIgnoredWhileAway() {
        clock.advance(by: work - 5)
        engine.systemWillSleep()
        clock.advance(by: 15)
        XCTAssertNil(engine.tick(), "no break fires while the display is asleep")
        XCTAssertEqual(engine.phase, .working)
        XCTAssertTrue(engine.isAway)
    }

    func testPausedTimerStaysPausedAfterLongSleep() {
        clock.advance(by: 100)
        engine.pause()
        engine.systemWillSleep()
        clock.advance(by: 3600)
        XCTAssertNil(engine.systemDidWake())
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, work - 100)
    }

    func testNestedSleepSignalsAreHandledOnce() {
        clock.advance(by: 100)
        engine.systemWillSleep()       // display sleeps
        clock.advance(by: 60)
        engine.systemWillSleep()       // then the system sleeps
        clock.advance(by: 5)
        XCTAssertNil(engine.systemDidWake()) // system wakes: 65 s away, measured from the first signal
        XCTAssertFalse(engine.isAway)
        XCTAssertEqual(engine.remainingSeconds, work)
        let afterFirstWake = engine.state
        clock.advance(by: 2)
        XCTAssertNil(engine.systemDidWake()) // display wakes: nothing left to do
        XCTAssertEqual(engine.state, afterFirstWake)
    }

    func testWakeWithoutSleepIsNoOp() {
        clock.advance(by: 100)
        let before = engine.state
        XCTAssertNil(engine.systemDidWake())
        XCTAssertEqual(engine.state, before)
    }

    func testRestoreClearsAwayState() {
        engine.systemWillSleep()
        engine.restore(nil)
        XCTAssertFalse(engine.isAway)
    }
}
