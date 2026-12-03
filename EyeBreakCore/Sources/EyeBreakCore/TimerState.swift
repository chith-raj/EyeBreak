import Foundation

/// The complete, persistable state of the timer.
public struct TimerState: Codable, Equatable, Sendable {
    /// Whether the current phase is counting down, and how its remaining time is stored.
    public enum Status: Codable, Equatable, Sendable {
        /// Counting down to a wall-clock deadline.
        case running(deadline: Date)
        /// Frozen with this much of the phase left.
        case paused(remaining: TimeInterval)
    }

    public var phase: TimerPhase
    public var status: Status

    public init(phase: TimerPhase, status: Status) {
        self.phase = phase
        self.status = status
    }

    public var isRunning: Bool {
        if case .running = status { return true }
        return false
    }

    /// The instant the current phase ends, while running.
    public var deadline: Date? {
        if case .running(let deadline) = status { return deadline }
        return nil
    }

    /// Time left in the current phase, never negative.
    ///
    /// While running this is derived from the deadline on every call
    /// (`max(0, deadline - now)`), so it cannot drift.
    public func remainingSeconds(at now: Date) -> TimeInterval {
        switch status {
        case .running(let deadline): max(0, deadline.timeIntervalSince(now))
        case .paused(let remaining): max(0, remaining)
        }
    }

    /// A work interval that has not been started yet.
    public static func idle(_ configuration: TimerConfiguration) -> TimerState {
        TimerState(phase: .working, status: .paused(remaining: configuration.workDuration))
    }
}
