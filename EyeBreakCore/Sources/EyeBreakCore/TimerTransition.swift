import Foundation

/// A change of phase reported by ``TimerEngine``. Returned (not called back),
/// so callers decide what side effects to run.
public struct TimerTransition: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        /// The work interval ran out: time to rest. The only reason that
        /// should produce a notification.
        case workCompleted
        /// The break ran out.
        case breakCompleted
        /// The user skipped the break.
        case breakSkipped
        /// The user restarted the work interval during a break.
        case restarted
        /// The system slept / display was off for at least a break's length,
        /// so the break is considered taken.
        case restedWhileAway
    }

    public let from: TimerPhase
    public let to: TimerPhase
    public let reason: Reason
    public let date: Date

    public init(from: TimerPhase, to: TimerPhase, reason: Reason, date: Date) {
        self.from = from
        self.to = to
        self.reason = reason
        self.date = date
    }
}
