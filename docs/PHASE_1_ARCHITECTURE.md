# EyeBreak — Phase 1 Architecture & Implementation Plan

Status: implemented (see "Verification status" at the end for what has and has not been executed).

## 1. Starting point (Step 1 findings)

| Item | Finding |
|---|---|
| Repository | None existed. Greenfield project, nothing to preserve or migrate. |
| Xcode project | None. Created by hand (see §8 "Risks"). |
| Swift version | Swift 6 language mode (`swift-tools-version: 6.0`, `SWIFT_VERSION = 6.0`). |
| Deployment target | macOS 14.0 (spec minimum; needed for `@Observable`). |
| Entry point / resources | None. Created: `EyeBreakApp.swift`, asset catalog, entitlements. |
| Build host used for this work | Linux cloud container, **no macOS/Xcode**. Swift 6.0.3 for Linux was available, so the Foundation-only core and its tests were built and run here. The AppKit/SwiftUI layer must be built on a Mac. |

## 2. Repository layout

```
EyeBreak/
├── EyeBreak.xcodeproj/                 Xcode 16+ project (synchronized folder, objectVersion 77)
│   └── xcshareddata/xcschemes/EyeBreak.xcscheme
├── EyeBreak/                           macOS app target (AppKit + SwiftUI + UserNotifications)
│   ├── EyeBreakApp.swift               @main, MenuBarExtra scene, AppDelegate lifecycle
│   ├── AppCoordinator.swift            glue: engine ↔ ticker ↔ notifications ↔ window ↔ persistence
│   ├── NotificationManager.swift       UNUserNotificationCenter wrapper
│   ├── BreakWindowManager.swift        single reusable non-activating NSPanel
│   ├── Views/MenuBarView.swift         popover content + menu-bar label
│   ├── Views/BreakView.swift           break card shown in the panel
│   ├── Views/Theme.swift               soft-green accent, shared styling
│   ├── Assets.xcassets                 AccentColor (light/dark), AppIcon slots
│   └── EyeBreak.entitlements           App Sandbox
├── EyeBreakCore/                       local Swift package — Foundation only, no UI
│   ├── Sources/EyeBreakCore/
│   │   ├── TimerPhase.swift            working / resting
│   │   ├── TimerState.swift            phase + status(running(deadline) | paused(remaining))
│   │   ├── TimerConfiguration.swift    1200 s / 20 s defaults, dev overrides
│   │   ├── TimeProvider.swift          injectable clock
│   │   ├── TimerEngine.swift           all timer rules and transitions
│   │   ├── TimerStateStore.swift       UserDefaults persistence (versioned JSON)
│   │   └── Countdown.swift             display rounding, formatting, tick scheduling
│   └── Tests/EyeBreakCoreTests/        XCTest suites (see §7)
└── docs/PHASE_1_ARCHITECTURE.md
```

**Why a local package for the core:** it physically prevents the timer logic from importing SwiftUI/AppKit (principle 4), it builds and tests with plain `swift test` on any machine (including CI without Xcode), and Xcode picks it up automatically through the project's local package reference.

## 3. State model and ownership

```swift
enum TimerPhase { case working, resting }

struct TimerState {
    var phase: TimerPhase
    var status: Status            // single source of truth
    enum Status {
        case running(deadline: Date)       // wall-clock instant the phase ends
        case paused(remaining: TimeInterval)
    }
    // derived: isRunning, deadline, remainingSeconds(at:)
}
```

- There is **no separate "paused" phase**: pausing changes `status`, never `phase`, so the active phase is always preserved.
- Invalid combinations (running without a deadline, paused with a deadline) are unrepresentable.
- `remainingSeconds = max(0, deadline − now)` while running; the frozen value while paused.

**Ownership chain** (one owner per piece of state):

```
AppDelegate ──owns──▶ AppCoordinator (@MainActor, @Observable)
                         ├── TimerEngine          ← the only owner of TimerState
                         ├── TimerStateStore      ← persistence (write-through on change)
                         ├── NotificationManager  ← permission status, posting
                         ├── BreakWindowManager   ← the one NSPanel
                         └── tick Task            ← at most one
SwiftUI views ──read──▶ AppCoordinator's published display values; ──call──▶ its intent methods
```

Views never touch the engine. The menu-bar popover being open or closed has no effect on any of the above: the coordinator is created by the app delegate at launch, not by a view.

## 4. Timer lifecycle

### Engine API (all synchronous, deterministic given the injected clock)

| Method | Behaviour |
|---|---|
| `start()` | Fresh work interval; **no-op if already running** (guards repeated start). |
| `pause()` | Settles any already-expired deadline first, then freezes remaining time. No-op if paused. |
| `resume()` | `deadline = now + remaining`. No-op if running. |
| `restart()` | Fresh work interval from any state. |
| `skipBreak()` | Resting → fresh work interval. No-op while working. |
| `tick()` | If running and `deadline ≤ now` → `completePhase()`. Otherwise nothing. |
| `completePhase()` | Ends the current phase now and starts the next one, running. |
| `systemWillSleep()` / `systemDidWake()` | Away handling (see below). |
| `restore(_:)` | Relaunch recovery (see §6). |

Methods that can change the phase return a `TimerTransition?` (`from`, `to`, `reason`, `date`). The coordinator reacts to the returned value; there are no callbacks, so there is no re-entrancy and no actor-isolation ambiguity.

Transition reasons: `workCompleted` (the only one that sends a notification), `breakCompleted`, `breakSkipped`, `restarted`, `restedWhileAway`.

### Accuracy (no drift)

- The countdown is **never** decremented per callback. Every read computes `deadline − now`.
- A late, early or skipped tick therefore cannot accumulate error; it can only delay the *moment the transition is noticed*, and the next phase is then scheduled from the actual `now` (no cascade of catch-up transitions).
- **Exactly-once transitions:** a transition replaces the deadline with a future one in the same synchronous call, so any repeated `tick()` at the same instant sees a running, unexpired phase and does nothing. Covered by tests.

### Ticker (coordinator)

- One `Task` on the main actor, stored in `tickTask`. It's created only if `tickTask == nil` and the engine is running and not away; it's cancelled and set to `nil` when the engine pauses or the system sleeps, and on termination.
- Each iteration sleeps until the displayed whole-second value is due to change (`Countdown.tickDelay`, clamped to 0.05–1 s), so the display updates on the second and the phase boundary is noticed within ~20 ms instead of up to 1 s late.
- While the timer runs, the coordinator holds a `ProcessInfo` activity (`.userInitiatedAllowingIdleSystemSleep`) so App Nap doesn't throttle the ticker of this windowless app. It doesn't prevent system or display sleep. It is released while paused.

### Clock strategy (spec §6 "monotonic clock")

Decision: **wall-clock `Date` deadlines as the single source of truth**, with explicit sleep/wake handling, rather than a monotonic clock.

- A monotonic in-session clock (`SuspendingClock`/`ContinuousClock`) can't be persisted across relaunch, so a wall-clock deadline would be needed anyway. Two clocks means two sources of truth that can disagree.
- The two problems monotonic clocks solve are handled directly:
  - *Sleep*: handled by explicit sleep/wake notifications (below), which also lets us apply a meaningful product rule instead of whatever the clock happens to do.
  - *Wall-clock jumps*: a forward jump can end a phase early (harmless: same as a late tick). A backward jump that would make `remaining` exceed the phase's full length is clamped back to the full length on the next tick.
- The clock is injected (`TimeProvider`), so all of this is unit-tested with a manual clock.

### Sleep / wake / display-sleep policy

The coordinator maps `NSWorkspace` `willSleep`/`screensDidSleep` → `engine.systemWillSleep()` and `didWake`/`screensDidWake` → `engine.systemDidWake()`.

- While away, `tick()` is ignored and the ticker is stopped (no break fires into an empty room).
- Nested signals (screens sleep, then system sleeps, then both wake) are handled once: the first "sleep" sets `awaySince`, the first "wake" consumes it.
- On wake, if the timer is running:
  - **Away ≥ break duration (20 s):** the user's eyes were off the screen at least as long as a break, so a **fresh 20-minute work interval** starts. No notification, no break window. A break in progress is considered done.
  - **Away < break duration:** nothing special; remaining time is recalculated from the deadline, and an expired deadline transitions normally.
- If the timer is paused, it stays paused.

## 5. Notification lifecycle

1. `launch()` → `NotificationManager.configure()`: sets itself as `UNUserNotificationCenter` delegate, reads settings, and requests `[.alert, .sound]` **only if status is `.notDetermined`**.
2. On `workCompleted` only: re-reads authorization; if not authorized, returns silently (the break window still appears). Otherwise it posts the request with the **fixed identifier** `dev.eyebreak.break-reminder`, which replaces rather than duplicates any earlier reminder. Title: "EyeBreak — Time to rest". Body: "Look at something approximately 20 feet away for 20 seconds."
3. On any transition into `working`: the delivered reminder is removed from Notification Center, so stale reminders don't pile up.
4. Foreground presentation: the delegate returns `[.banner, .sound, .list]`.
5. All errors are logged (`os.Logger`) and swallowed. The engine never waits on or learns about notification outcomes.
6. The popover shows permission state; if denied, it links to System Settings ▸ Notifications.

## 6. Persistence and relaunch

- Store: `UserDefaults`, key `EyeBreak.timerState`, JSON `{version: 1, state: TimerState}`. Write-through: the coordinator saves whenever `engine.state` differs from the last saved value. Because the deadline doesn't change while running, this is a handful of writes per cycle, not one per tick. Also saved on `applicationWillTerminate`.
- Settings: `EyeBreak.showsBreakWindow` (Bool, default `true`).
- Nothing else is persisted (no history or analytics).

`restore(_:)` rules on launch:

| Saved state | Result |
|---|---|
| None, undecodable, or unknown version | Fresh work interval (`startedFresh(.noSavedSession / .invalid)`) |
| Running, deadline in future, `remaining ≤ phase duration + 2 s` | Restored as-is (same deadline) |
| Running, deadline passed | Fresh work interval (`.expired`). The app wasn't running, so we can't know whether the user was at the screen, and an instant "rest now" at login would be noise. |
| Running, remaining far greater than phase duration (clock change or corruption) | Fresh work interval (`.invalid`) |
| Paused, `0 < remaining ≤ phase duration` | Restored paused (the user chose to pause) |
| Paused, out of range / non-finite | Fresh work interval (`.invalid`) |

If the restored phase is `resting`, the break window is shown again (no new notification).

## 7. Window lifecycle

- `BreakWindowManager` lazily creates **one** `NSPanel` subclass and reuses it for the app's lifetime. A `isPresented` flag (not `isVisible`, which stays true during the fade-out) makes `show()` idempotent, and a generation counter stops a late fade-out completion from hiding a panel that was shown again in the meantime.
- Panel: `[.borderless, .nonactivatingPanel]`, `.floating` level, joins all Spaces and full-screen apps, `hidesOnDeactivate = false`, transparent background with a SwiftUI rounded-material card, movable by background. Shown with `orderFrontRegardless()`, so it **doesn't activate the app or take keyboard focus**. It can become key only when the user clicks it, after which Esc dismisses it.
- Placement: top-right of the visible frame of the screen under the mouse pointer.
- Show: on `workCompleted` (and on relaunch into a break) if "Show break window" is on.
  Hide: on any transition into `working`, or when the user turns the setting off. **Dismiss only hides the panel**; the engine is untouched and the break continues to its natural end.
- Fade in/out 0.2 s, skipped when Reduce Motion is on.

## 8. Technical risks and mitigations

| Risk | Mitigation |
|---|---|
| Hand-written `project.pbxproj` (no Xcode available to generate it) | Smallest possible project: Xcode 16 synchronized root group (new files are picked up automatically), one target, one local package. Structure checked here by a parser script (balanced syntax, every referenced object ID exists). **First open in Xcode is the real test.** Fallback: create a new macOS App project in Xcode, drag in the `EyeBreak/` folder and add `EyeBreakCore` as a local package. |
| Swift 6 strict concurrency vs. AppKit/UserNotifications callbacks | All app types are `@MainActor`; `@preconcurrency import UserNotifications`; NotificationCenter observers hop with `MainActor.assumeIsolated` on the `.main` queue; delegate callbacks are `nonisolated` and only touch Sendable values. The engine isn't Sendable and is only ever touched from the main actor via the coordinator. |
| App Nap delaying the ticker of a windowless app | `ProcessInfo` activity while running; deadline math makes any residual delay non-cumulative. |
| `UNUserNotificationCenter` requires a real app bundle | Only used in the app target. Unit tests never touch it. |
| Notification permission denied | Timer and break window are independent of it; popover shows status and a Settings link. |
| Wall-clock changes | Clamp on backward jumps; forward jumps end the phase early (acceptable). |
| Ad-hoc signing (`CODE_SIGN_IDENTITY = "-"`) | Builds and runs locally without a team. To distribute, set a Development Team. Notification permission is tied to the bundle ID `dev.eyebreak.EyeBreak`. |

## 9. Testing approach

- `EyeBreakCore` tests use a `ManualClock` (`now` + `advance(by:)`), so a 20-minute interval runs in microseconds, and an in-memory/suite-scoped `UserDefaults`.
- Suites: `TimerEngineTests`, `TimerTransitionTests`, `SleepWakeTests`, `TimerRestoreTests` (relaunch and persistence), `TimerConfigurationTests`, `CountdownTests`.
- Boundaries covered: tick 1 ms before the deadline vs. exactly at it, duplicate ticks, very late ticks, pause racing an unprocessed expiry, backward clock jumps, nested sleep signals, corrupt or old persisted data.
- No unit test touches notifications, windows or real time.
- Manual end-to-end on a Mac is accelerated with launch arguments read by `TimerConfiguration.resolved(from:)`: `-EyeBreakWorkDuration 30 -EyeBreakBreakDuration 10` (pre-added to the scheme, disabled by default).

## 10. Out of scope for Phase 1

Configurable durations UI, launch at login, statistics/history, idle detection beyond sleep/display-sleep, sounds selection, localization beyond English, distribution/notarization.

## 11. Verification status

See the completion report in the README ("Phase 1 status"). In short: the core package is built and tested on Linux with Swift 6.0.3. The app target, the Xcode project and every UI behaviour are **unverified until built and run on a Mac**.
