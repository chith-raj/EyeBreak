import Foundation

/// Persists the timer state between launches.
public protocol TimerStateStore {
    /// The saved state, or `nil` if there is none or it can't be read.
    func load() -> TimerState?
    func save(_ state: TimerState)
    func clear()
}

/// Stores the state as versioned JSON in `UserDefaults`.
public struct UserDefaultsTimerStateStore: TimerStateStore {
    public static let defaultKey = "EyeBreak.timerState"
    static let currentVersion = 1

    private struct Envelope: Codable {
        var version: Int
        var state: TimerState
    }

    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = Self.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> TimerState? {
        guard let data = defaults.data(forKey: key),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.version == Self.currentVersion
        else { return nil }
        return envelope.state
    }

    public func save(_ state: TimerState) {
        guard let data = try? JSONEncoder().encode(Envelope(version: Self.currentVersion, state: state)) else {
            return
        }
        defaults.set(data, forKey: key)
    }

    public func clear() {
        defaults.removeObject(forKey: key)
    }
}
