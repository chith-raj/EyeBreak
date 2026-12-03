import XCTest
@testable import EyeBreakCore

final class TimerConfigurationTests: XCTestCase {
    func testResolvedWithoutOverridesIsStandard() {
        XCTAssertEqual(TimerConfiguration.resolved(from: makeIsolatedDefaults()), .standard)
    }

    func testOverridesShortenIntervalsForManualTesting() {
        let defaults = makeIsolatedDefaults()
        defaults.set(30, forKey: TimerConfiguration.workDurationOverrideKey)
        defaults.set(10, forKey: TimerConfiguration.breakDurationOverrideKey)
        let config = TimerConfiguration.resolved(from: defaults)
        XCTAssertEqual(config.workDuration, 30)
        XCTAssertEqual(config.breakDuration, 10)
    }

    func testInvalidOverridesAreIgnored() {
        let defaults = makeIsolatedDefaults()
        defaults.set(-5, forKey: TimerConfiguration.workDurationOverrideKey)
        defaults.set("abc", forKey: TimerConfiguration.breakDurationOverrideKey)
        XCTAssertEqual(TimerConfiguration.resolved(from: defaults), .standard)
    }

    func testDurationsAreClampedToAMinimum() {
        let config = TimerConfiguration(workDuration: 0, breakDuration: .nan)
        XCTAssertEqual(config.workDuration, TimerConfiguration.minimumDuration)
        XCTAssertEqual(config.breakDuration, 20)
    }

    func testDurationPerPhase() {
        XCTAssertEqual(TimerConfiguration.standard.duration(of: .working), 1200)
        XCTAssertEqual(TimerConfiguration.standard.duration(of: .resting), 20)
    }
}
