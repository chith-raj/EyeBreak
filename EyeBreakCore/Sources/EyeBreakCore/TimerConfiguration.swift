import Foundation

/// Phase durations. Phase 1 has no UI for changing them; the defaults are the
/// 20-20-20 rule.
public struct TimerConfiguration: Equatable, Sendable {
    /// Launch-argument / defaults keys used only to shorten intervals for
    /// manual testing, e.g. `-EyeBreakWorkDuration 30 -EyeBreakBreakDuration 10`.
    public static let workDurationOverrideKey = "EyeBreakWorkDuration"
    public static let breakDurationOverrideKey = "EyeBreakBreakDuration"

    /// 20 minutes of work, 20 seconds of rest.
    public static let standard = TimerConfiguration(workDuration: 20 * 60, breakDuration: 20)

    /// Shortest accepted duration, so a bad override can't create a busy loop.
    public static let minimumDuration: TimeInterval = 1

    public let workDuration: TimeInterval
    public let breakDuration: TimeInterval

    public init(workDuration: TimeInterval, breakDuration: TimeInterval) {
        self.workDuration = Self.sanitized(workDuration, fallback: Self.standardWork)
        self.breakDuration = Self.sanitized(breakDuration, fallback: Self.standardBreak)
    }

    public func duration(of phase: TimerPhase) -> TimeInterval {
        switch phase {
        case .working: workDuration
        case .resting: breakDuration
        }
    }

    /// The standard configuration, with any positive overrides found in `defaults`
    /// (the argument domain makes launch arguments visible here).
    public static func resolved(from defaults: UserDefaults) -> TimerConfiguration {
        func override(_ key: String) -> TimeInterval? {
            let value = defaults.double(forKey: key)
            return value >= minimumDuration && value.isFinite ? value : nil
        }
        return TimerConfiguration(
            workDuration: override(workDurationOverrideKey) ?? standardWork,
            breakDuration: override(breakDurationOverrideKey) ?? standardBreak
        )
    }

    private static let standardWork: TimeInterval = 20 * 60
    private static let standardBreak: TimeInterval = 20

    private static func sanitized(_ value: TimeInterval, fallback: TimeInterval) -> TimeInterval {
        guard value.isFinite else { return fallback }
        return max(minimumDuration, value)
    }
}
