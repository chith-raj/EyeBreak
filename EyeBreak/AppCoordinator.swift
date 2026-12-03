import AppKit
import EyeBreakCore
import Observation
import os
import SwiftUI

/// Connects the timer engine to the ticker, persistence, notifications and the
/// break window, and exposes display state to SwiftUI.
///
/// Lives for the whole app run (owned by ``AppDelegate``), independent of
/// whether the menu-bar popover is open.
@MainActor
@Observable
final class AppCoordinator {
    // MARK: Display state (each assigned only when it changes, so views that
    // don't read the countdown aren't re-rendered every second)

    private(set) var phase: TimerPhase = .working
    private(set) var isRunning = false
    private(set) var isIdle = true
    private(set) var remainingSeconds = 0

    var phaseDuration: TimeInterval { configuration.duration(of: phase) }
    var fractionRemaining: Double { Countdown.fractionRemaining(TimeInterval(remainingSeconds), of: phaseDuration) }

    /// User setting: show the floating window when a break starts.
    private(set) var showsBreakWindow: Bool

    let notifications: NotificationManager

    // MARK: Private

    static let showsBreakWindowKey = "EyeBreak.showsBreakWindow"

    let configuration: TimerConfiguration
    private let engine: TimerEngine
    private let store: any TimerStateStore
    private let defaults: UserDefaults
    private let breakWindow = BreakWindowManager()
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var appNapActivity: NSObjectProtocol?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var lastSavedState: TimerState?
    @ObservationIgnored private var hasLaunched = false
    private let log = Logger(subsystem: "dev.eyebreak.EyeBreak", category: "coordinator")

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        configuration = TimerConfiguration.resolved(from: defaults)
        engine = TimerEngine(configuration: configuration)
        store = UserDefaultsTimerStateStore(defaults: defaults)
        notifications = NotificationManager()
        showsBreakWindow = defaults.object(forKey: Self.showsBreakWindowKey) as? Bool ?? true
    }

    // MARK: - Lifecycle

    /// Called once from `applicationDidFinishLaunching`.
    func launch() {
        guard !hasLaunched else { return }
        hasLaunched = true

        let outcome = engine.restore(store.load())
        log.info("Launch restore: \(String(describing: outcome), privacy: .public)")
        refresh()
        if engine.phase == .resting {
            presentBreakWindow() // relaunched mid-break: show it again, without a new notification
        }

        observeWorkspace()
        notifications.configure()
    }

    /// Called from `applicationWillTerminate`.
    func prepareForTermination() {
        store.save(engine.state)
        lastSavedState = engine.state
        tickTask?.cancel()
        tickTask = nil
        endAppNapActivity()
        breakWindow.hide(animated: false)
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    // MARK: - User intents

    func togglePause() {
        if engine.isRunning {
            apply(engine.pause())
        } else if engine.isIdle {
            apply(engine.start())
        } else {
            apply(engine.resume())
        }
    }

    func restart() { apply(engine.restart()) }

    func skipBreak() { apply(engine.skipBreak()) }

    /// Hides the break window only. The break keeps counting down.
    func dismissBreakWindow() { breakWindow.hide() }

    func setShowsBreakWindow(_ enabled: Bool) {
        guard enabled != showsBreakWindow else { return }
        showsBreakWindow = enabled
        defaults.set(enabled, forKey: Self.showsBreakWindowKey)
        if enabled, phase == .resting {
            presentBreakWindow()
        } else if !enabled {
            breakWindow.hide()
        }
    }

    // MARK: - Engine → side effects

    private func apply(_ transition: TimerTransition?) {
        // Publish the new state first so a window shown below renders current values.
        refresh()
        if let transition {
            log.info("Transition \(transition.from.rawValue, privacy: .public) → \(transition.to.rawValue, privacy: .public) (\(String(describing: transition.reason), privacy: .public))")
            switch transition.to {
            case .resting:
                if transition.reason == .workCompleted {
                    notifications.postBreakReminder()
                }
                presentBreakWindow()
            case .working:
                breakWindow.hide()
                notifications.clearBreakReminder()
            }
        }
    }

    /// Publishes display values, persists changes, and starts/stops the ticker.
    private func refresh() {
        let state = engine.state
        let seconds = Countdown.displaySeconds(engine.remainingSeconds)
        if phase != state.phase { phase = state.phase }
        if isRunning != state.isRunning { isRunning = state.isRunning }
        if isIdle != engine.isIdle { isIdle = engine.isIdle }
        if remainingSeconds != seconds { remainingSeconds = seconds }

        if state != lastSavedState {
            store.save(state)
            lastSavedState = state
        }

        if state.isRunning && !engine.isAway {
            startTickerIfNeeded()
        } else {
            stopTicker()
        }
        if state.isRunning {
            beginAppNapActivity()
        } else {
            endAppNapActivity()
        }
    }

    private func presentBreakWindow() {
        guard showsBreakWindow else { return }
        breakWindow.show(BreakView(coordinator: self))
    }

    // MARK: - Ticker (at most one task)

    private func startTickerIfNeeded() {
        guard tickTask == nil else { return }
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let delay = self?.nextTickDelay() else { return }
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }

    private func stopTicker() {
        tickTask?.cancel()
        tickTask = nil
    }

    private func nextTickDelay() -> TimeInterval {
        Countdown.tickDelay(remaining: engine.remainingSeconds)
    }

    private func tick() {
        apply(engine.tick())
    }

    // MARK: - App Nap

    /// Keeps the ticker of this windowless app from being throttled while the
    /// timer runs. Allows idle system sleep and display sleep.
    private func beginAppNapActivity() {
        guard appNapActivity == nil else { return }
        appNapActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "EyeBreak countdown is running"
        )
    }

    private func endAppNapActivity() {
        guard let activity = appNapActivity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        appNapActivity = nil
    }

    // MARK: - Sleep / wake

    private func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        let away: [Notification.Name] = [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification]
        let back: [Notification.Name] = [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification]

        for name in away {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemWillSleep() }
            })
        }
        for name in back {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemDidWake() }
            })
        }
    }

    private func systemWillSleep() {
        engine.systemWillSleep()
        refresh()
    }

    private func systemDidWake() {
        apply(engine.systemDidWake())
    }
}
