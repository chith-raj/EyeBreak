import XCTest
@testable import EyeBreakCore

final class CountdownTests: XCTestCase {
    func testDisplaySecondsRoundsUp() {
        XCTAssertEqual(Countdown.displaySeconds(1200), 1200)
        XCTAssertEqual(Countdown.displaySeconds(1199.2), 1200)
        XCTAssertEqual(Countdown.displaySeconds(0.001), 1)
        XCTAssertEqual(Countdown.displaySeconds(0), 0)
        XCTAssertEqual(Countdown.displaySeconds(-3), 0)
        XCTAssertEqual(Countdown.displaySeconds(.nan), 0)
    }

    func testClockString() {
        XCTAssertEqual(Countdown.clockString(1200), "20:00")
        XCTAssertEqual(Countdown.clockString(1199), "19:59")
        XCTAssertEqual(Countdown.clockString(65), "1:05")
        XCTAssertEqual(Countdown.clockString(20), "0:20")
        XCTAssertEqual(Countdown.clockString(0), "0:00")
        XCTAssertEqual(Countdown.clockString(-4), "0:00")
    }

    func testFractionRemaining() {
        XCTAssertEqual(Countdown.fractionRemaining(10, of: 20), 0.5)
        XCTAssertEqual(Countdown.fractionRemaining(30, of: 20), 1)
        XCTAssertEqual(Countdown.fractionRemaining(-1, of: 20), 0)
        XCTAssertEqual(Countdown.fractionRemaining(5, of: 0), 0)
    }

    func testTickDelayLandsJustAfterTheNextSecondBoundary() {
        XCTAssertEqual(Countdown.tickDelay(remaining: 10.3), 0.32, accuracy: 1e-9)
        XCTAssertEqual(Countdown.tickDelay(remaining: 10.0), 1, accuracy: 1e-9)
        XCTAssertEqual(Countdown.tickDelay(remaining: 10.999), 1, accuracy: 1e-9)
        XCTAssertEqual(Countdown.tickDelay(remaining: 10.01), 0.05, accuracy: 1e-9)
        XCTAssertEqual(Countdown.tickDelay(remaining: 0), 0.05, accuracy: 1e-9)
    }

    func testTickDelayAlwaysReachesTheBoundary() {
        // After sleeping `tickDelay`, the displayed value must have changed.
        for hundredths in 1...300 {
            let remaining = 5 + Double(hundredths) / 100
            let after = remaining - Countdown.tickDelay(remaining: remaining)
            XCTAssertLessThan(Countdown.displaySeconds(after), Countdown.displaySeconds(remaining),
                              "remaining = \(remaining)")
        }
    }
}
