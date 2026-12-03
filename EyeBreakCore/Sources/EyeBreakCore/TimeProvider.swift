import Foundation

/// Source of the current time. Injected into ``TimerEngine`` so tests can
/// control time instead of waiting for real intervals.
public protocol TimeProvider {
    var now: Date { get }
}

/// The real wall clock.
public struct SystemTimeProvider: TimeProvider {
    public init() {}
    public var now: Date { Date() }
}
