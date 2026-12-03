import XCTest
@testable import EyeBreakCore

/// Relaunch recovery and persistence.
final class TimerRestoreTests: XCTestCase {
    private var clock: ManualClock!
    private var engine: TimerEngine!

    override func setUp() {
        super.setUp()
        clock = ManualClock()
        engine = makeEngine(clock: clock)
    }

    private func running(_ phase: TimerPhase, remaining: TimeInterval) -> TimerState {
        TimerState(phase: phase, status: .running(deadline: clock.now.addingTimeInterval(remaining)))
    }

    // MARK: Restore rules

    func testNoSavedSessionStartsFreshWork() {
        XCTAssertEqual(engine.restore(nil), .startedFresh(.noSavedSession))
        XCTAssertEqual(engine.phase, .working)
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testValidRunningWorkIsRestoredWithSameDeadline() {
        let saved = running(.working, remaining: 754)
        XCTAssertEqual(engine.restore(saved), .resumedRunning)
        XCTAssertEqual(engine.state, saved)
        XCTAssertEqual(engine.remainingSeconds, 754)
    }

    func testValidRunningBreakIsRestored() {
        let saved = running(.resting, remaining: 7)
        XCTAssertEqual(engine.restore(saved), .resumedRunning)
        XCTAssertEqual(engine.phase, .resting)
        clock.advance(by: 7)
        XCTAssertEqual(engine.tick()?.reason, .breakCompleted)
    }

    func testValidPausedStateIsRestoredPaused() {
        let saved = TimerState(phase: .resting, status: .paused(remaining: 12))
        XCTAssertEqual(engine.restore(saved), .resumedPaused)
        XCTAssertEqual(engine.state, saved)
        clock.advance(by: 1000)
        XCTAssertEqual(engine.remainingSeconds, 12)
    }

    func testExpiredWorkDeadlineStartsFreshWork() {
        let saved = running(.working, remaining: -30)
        XCTAssertEqual(engine.restore(saved), .startedFresh(.expired))
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testExpiredBreakDeadlineStartsFreshWork() {
        XCTAssertEqual(engine.restore(running(.resting, remaining: -1)), .startedFresh(.expired))
        XCTAssertEqual(engine.phase, .working)
    }

    func testDeadlineExactlyNowIsExpired() {
        XCTAssertEqual(engine.restore(running(.working, remaining: 0)), .startedFresh(.expired))
    }

    func testDeadlineFarInTheFutureIsInvalid() {
        XCTAssertEqual(engine.restore(running(.working, remaining: work + 3600)), .startedFresh(.invalid))
        XCTAssertEqual(engine.remainingSeconds, work)
    }

    func testDeadlineSlightlyBeyondFullDurationIsTolerated() {
        XCTAssertEqual(engine.restore(running(.working, remaining: work + 1)), .resumedRunning)
    }

    func testBreakDeadlineLongerThanABreakIsInvalid() {
        XCTAssertEqual(engine.restore(running(.resting, remaining: 300)), .startedFresh(.invalid))
        XCTAssertEqual(engine.phase, .working)
    }

    func testOutOfRangePausedValuesAreInvalid() {
        for remaining in [0, -5, work + 1, .infinity, .nan] {
            let outcome = engine.restore(TimerState(phase: .working, status: .paused(remaining: remaining)))
            XCTAssertEqual(outcome, .startedFresh(.invalid), "remaining = \(remaining)")
            XCTAssertTrue(engine.isRunning)
        }
    }

    func testRestoreUsesCurrentConfiguration() {
        // Saved under the standard config, relaunched with 30 s intervals: 754 s left is no longer plausible.
        let short = makeEngine(clock: clock, configuration: TimerConfiguration(workDuration: 30, breakDuration: 10))
        XCTAssertEqual(short.restore(running(.working, remaining: 754)), .startedFresh(.invalid))
        XCTAssertEqual(short.remainingSeconds, 30)
    }

    // MARK: Persistence round trip (simulated relaunch)

    func testRunningSessionSurvivesRelaunch() {
        let store = UserDefaultsTimerStateStore(defaults: makeIsolatedDefaults())
        engine.start()
        clock.advance(by: 300)
        store.save(engine.state)

        clock.advance(by: 60) // app was quit for a minute
        let relaunched = makeEngine(clock: clock)
        XCTAssertEqual(relaunched.restore(store.load()), .resumedRunning)
        XCTAssertEqual(relaunched.remainingSeconds, work - 360)
    }

    func testPausedSessionSurvivesRelaunch() {
        let store = UserDefaultsTimerStateStore(defaults: makeIsolatedDefaults())
        engine.start()
        clock.advance(by: 300)
        engine.pause()
        store.save(engine.state)

        clock.advance(by: 86_400)
        let relaunched = makeEngine(clock: clock)
        XCTAssertEqual(relaunched.restore(store.load()), .resumedPaused)
        XCTAssertEqual(relaunched.remainingSeconds, work - 300)
    }

    func testStoreRoundTripsEveryShape() {
        let store = UserDefaultsTimerStateStore(defaults: makeIsolatedDefaults())
        let states = [
            TimerState.idle(.standard),
            TimerState(phase: .working, status: .running(deadline: Date(timeIntervalSince1970: 1_800_000_000.25))),
            TimerState(phase: .resting, status: .paused(remaining: 7.5)),
        ]
        for state in states {
            store.save(state)
            XCTAssertEqual(store.load(), state)
        }
    }

    func testStoreReturnsNilWhenEmptyOrCleared() {
        let store = UserDefaultsTimerStateStore(defaults: makeIsolatedDefaults())
        XCTAssertNil(store.load())
        store.save(.idle(.standard))
        store.clear()
        XCTAssertNil(store.load())
    }

    func testCorruptPersistedDataIsIgnored() {
        let defaults = makeIsolatedDefaults()
        defaults.set(Data("not json".utf8), forKey: UserDefaultsTimerStateStore.defaultKey)
        let store = UserDefaultsTimerStateStore(defaults: defaults)
        XCTAssertNil(store.load())
        XCTAssertEqual(engine.restore(store.load()), .startedFresh(.noSavedSession))
    }

    func testUnknownSchemaVersionIsIgnored() {
        let defaults = makeIsolatedDefaults()
        let json = #"{"version":99,"state":{"phase":"working","status":{"paused":{"remaining":10}}}}"#
        defaults.set(Data(json.utf8), forKey: UserDefaultsTimerStateStore.defaultKey)
        XCTAssertNil(UserDefaultsTimerStateStore(defaults: defaults).load())
    }

    func testWrongTypeUnderKeyIsIgnored() {
        let defaults = makeIsolatedDefaults()
        defaults.set("a string", forKey: UserDefaultsTimerStateStore.defaultKey)
        XCTAssertNil(UserDefaultsTimerStateStore(defaults: defaults).load())
    }
}
