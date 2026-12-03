import Foundation

/// All timer rules for the 20-20-20 cycle. UI-free and deterministic for a
/// given ``TimeProvider``.
///
/// - Remaining time is always computed from a deadline, never decremented,
///   so irregular ``tick()`` calls cannot cause drift.
/// - Every method that can change the phase returns the resulting
///   ``TimerTransition`` (or `nil`). A transition moves the deadline into the
///   future in the same call, so repeated ticks can't repeat it.
/// - Not thread-safe by design: own it from a single actor (the app uses the
///   main actor).
public final class TimerEngine {
    public enum RestoreOutcome: Equatable, Sendable {
        case resumedRunning
        case resumedPaused
        case startedFresh(FreshStartReason)
    }

    public enum FreshStartReason: Equatable, Sendable {
        case noSavedSession
        case expired
        case invalid
    }

    /// Slack allowed when a saved/running deadline lies slightly further away
    /// than a full phase (rounding, clock adjustments).
    public static let clockSkewTolerance: TimeInterval = 2

    public let configuration: TimerConfiguration
    public private(set) var state: TimerState

    /// When the current away period (system or display sleep) began.
    public private(set) var awaySince: Date?

    private let clock: any TimeProvider

    public init(
        configuration: TimerConfiguration = .standard,
        clock: any TimeProvider = SystemTimeProvider()
    ) {
        self.configuration = configuration
        self.clock = clock
        self.state = .idle(configuration)
    }

    // MARK: - Derived values

    public var now: Date { clock.now }
    public var phase: TimerPhase { state.phase }
    public var isRunning: Bool { state.isRunning }
    public var isAway: Bool { awaySince != nil }

    /// `max(0, deadline - now)` while running; the frozen value while paused.
    public var remainingSeconds: TimeInterval { state.remainingSeconds(at: clock.now) }

    /// A work interval that has never been started (shows "Start" rather than "Resume").
    public var isIdle: Bool { state == .idle(configuration) }

    // MARK: - Commands

    /// Begins a fresh work interval. Does nothing if the timer is already running.
    @discardableResult
    public func start() -> TimerTransition? {
        guard !state.isRunning else { return nil }
        return beginWork(reason: .restarted, at: clock.now)
    }

    /// Freezes the current phase. An already-expired deadline is settled first,
    /// so a late pause can't freeze a phase that should have ended.
    @discardableResult
    public func pause() -> TimerTransition? {
        let transition = tick()
        if case .running(let deadline) = state.status {
            state.status = .paused(remaining: max(0, deadline.timeIntervalSince(clock.now)))
        }
        return transition
    }

    /// Continues the paused phase from where it stopped. Does nothing if running.
    @discardableResult
    public func resume() -> TimerTransition? {
        guard case .paused(let remaining) = state.status else { return nil }
        guard remaining > 0 else { return completePhase() }
        state.status = .running(deadline: clock.now.addingTimeInterval(remaining))
        return nil
    }

    /// Starts a fresh work interval from any state.
    @discardableResult
    public func restart() -> TimerTransition? {
        beginWork(reason: .restarted, at: clock.now)
    }

    /// Ends the break immediately and starts a fresh work interval.
    /// Does nothing during a work interval.
    @discardableResult
    public func skipBreak() -> TimerTransition? {
        guard state.phase == .resting else { return nil }
        return beginWork(reason: .breakSkipped, at: clock.now)
    }

    /// Completes the current phase if its deadline has passed. Safe to call
    /// as often (or as rarely) as convenient. Ignored while away.
    @discardableResult
    public func tick() -> TimerTransition? {
        guard awaySince == nil, case .running(let deadline) = state.status else { return nil }
        let now = clock.now
        let remaining = deadline.timeIntervalSince(now)
        if remaining <= 0 {
            return completePhase()
        }
        // The wall clock moved backwards: never show more than a full phase.
        let fullDuration = configuration.duration(of: state.phase)
        if remaining > fullDuration + Self.clockSkewTolerance {
            state.status = .running(deadline: now.addingTimeInterval(fullDuration))
        }
        return nil
    }

    /// Ends the current phase now and starts the next one, running.
    @discardableResult
    public func completePhase() -> TimerTransition {
        let now = clock.now
        let from = state.phase
        let to = from.next
        state = TimerState(
            phase: to,
            status: .running(deadline: now.addingTimeInterval(configuration.duration(of: to)))
        )
        return TimerTransition(
            from: from,
            to: to,
            reason: from == .working ? .workCompleted : .breakCompleted,
            date: now
        )
    }

    // MARK: - Sleep / wake

    /// The system or display is going to sleep. Repeated calls keep the earliest time.
    public func systemWillSleep() {
        if awaySince == nil { awaySince = clock.now }
    }

    /// The system or display woke. If the user was away for at least a break's
    /// length, the break counts as taken and a fresh work interval starts;
    /// otherwise the deadline is simply re-evaluated. A paused timer stays paused.
    @discardableResult
    public func systemDidWake() -> TimerTransition? {
        guard let since = awaySince else { return nil }
        awaySince = nil
        guard state.isRunning else { return nil }
        let now = clock.now
        if now.timeIntervalSince(since) >= configuration.breakDuration {
            return beginWork(reason: .restedWhileAway, at: now)
        }
        return tick()
    }

    // MARK: - Relaunch

    /// Restores a previously saved state, or starts fresh when there is no
    /// valid, unexpired session. Never produces a transition.
    @discardableResult
    public func restore(_ saved: TimerState?) -> RestoreOutcome {
        awaySince = nil
        let now = clock.now
        guard let saved else {
            startFresh(at: now)
            return .startedFresh(.noSavedSession)
        }
        let fullDuration = configuration.duration(of: saved.phase)
        switch saved.status {
        case .paused(let remaining):
            guard remaining.isFinite, remaining > 0, remaining <= fullDuration else {
                startFresh(at: now)
                return .startedFresh(.invalid)
            }
            state = saved
            return .resumedPaused
        case .running(let deadline):
            let remaining = deadline.timeIntervalSince(now)
            guard remaining.isFinite, remaining <= fullDuration + Self.clockSkewTolerance else {
                startFresh(at: now)
                return .startedFresh(.invalid)
            }
            guard remaining > 0 else {
                startFresh(at: now)
                return .startedFresh(.expired)
            }
            state = saved
            return .resumedRunning
        }
    }

    // MARK: - Private

    private func startFresh(at now: Date) {
        state = TimerState(
            phase: .working,
            status: .running(deadline: now.addingTimeInterval(configuration.workDuration))
        )
    }

    /// Starts a fresh running work interval; reports a transition only when
    /// the phase actually changes.
    private func beginWork(reason: TimerTransition.Reason, at now: Date) -> TimerTransition? {
        let from = state.phase
        startFresh(at: now)
        guard from != .working else { return nil }
        return TimerTransition(from: from, to: .working, reason: reason, date: now)
    }
}
