import Foundation

/// Display and scheduling helpers for the countdown.
public enum Countdown {
    /// Whole seconds to show. Rounds up, so "0:00" is never displayed while
    /// time remains and the first second of a phase shows the full duration.
    public static func displaySeconds(_ remaining: TimeInterval) -> Int {
        guard remaining.isFinite, remaining > 0 else { return 0 }
        return Int(remaining.rounded(.up))
    }

    /// `m:ss`, e.g. "19:59", "0:20".
    public static func clockString(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        let minutes = seconds / 60
        let rest = seconds % 60
        return rest < 10 ? "\(minutes):0\(rest)" : "\(minutes):\(rest)"
    }

    /// Fraction of the phase still remaining, in 0...1.
    public static func fractionRemaining(_ remaining: TimeInterval, of duration: TimeInterval) -> Double {
        guard duration > 0, remaining.isFinite else { return 0 }
        return min(1, max(0, remaining / duration))
    }

    /// How long to wait before the next UI tick: just past the moment the
    /// displayed whole-second value changes (or the deadline is reached),
    /// clamped to 0.05...1 s.
    public static func tickDelay(remaining: TimeInterval) -> TimeInterval {
        guard remaining.isFinite, remaining > 0 else { return 0.05 }
        let fraction = remaining - remaining.rounded(.down)
        let untilChange = fraction > 0 ? fraction : 1
        return min(1, max(0.05, untilChange + 0.02))
    }
}
