import Foundation

/// The two phases of the 20-20-20 cycle.
///
/// There is deliberately no `paused` phase: pausing is a property of
/// ``TimerState/Status`` so the active phase is never lost.
public enum TimerPhase: String, Codable, Sendable, CaseIterable {
    /// Screen time; ends with a break reminder.
    case working
    /// The 20-second visual break.
    case resting

    /// The phase that follows this one.
    public var next: TimerPhase {
        switch self {
        case .working: .resting
        case .resting: .working
        }
    }
}
