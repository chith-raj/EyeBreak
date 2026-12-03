import Foundation
@testable import EyeBreakCore

/// A clock that only moves when told to.
final class ManualClock: TimeProvider {
    var now: Date

    init(_ start: Date = Date(timeIntervalSinceReferenceDate: 800_000_000)) {
        now = start
    }

    func advance(by seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }
}

/// Keeps state in memory instead of UserDefaults.
final class InMemoryTimerStateStore: TimerStateStore {
    var stored: TimerState?
    func load() -> TimerState? { stored }
    func save(_ state: TimerState) { stored = state }
    func clear() { stored = nil }
}

let work: TimeInterval = TimerConfiguration.standard.workDuration   // 1200
let rest: TimeInterval = TimerConfiguration.standard.breakDuration  // 20

func makeEngine(
    clock: ManualClock = ManualClock(),
    configuration: TimerConfiguration = .standard
) -> TimerEngine {
    TimerEngine(configuration: configuration, clock: clock)
}

/// A fresh suite so tests never touch the real app defaults.
func makeIsolatedDefaults() -> UserDefaults {
    let name = "EyeBreakTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}
