# EyeBreak

A tiny macOS menu-bar companion for the **20-20-20 rule**: every 20 minutes, look at something about 20 feet away for 20 seconds.

- Lives in the menu bar (no Dock icon, no main window).
- A native notification and a gentle, non-blocking floating card when it's time to rest.
- The card can be dismissed without stopping the break. Pause, Resume, Skip Break and Restart are always available.
- Survives sleep/wake and relaunch. Stores everything locally in `UserDefaults`. No network, no dependencies.

## Requirements

- macOS 14 or later
- Xcode 16 or later (the project uses Xcode 16 synchronized folders)

## Build and run

1. Open `EyeBreak.xcodeproj`.
2. Select the **EyeBreak** scheme and **My Mac**, then press ⌘R.
3. Look for the eye icon in the menu bar. On first launch macOS asks for notification permission.

The project signs to run locally (`CODE_SIGN_IDENTITY = "-"`), so no developer team is needed. To share builds, set your team under *Signing & Capabilities*.

From the command line:

```bash
xcodebuild -project EyeBreak.xcodeproj -scheme EyeBreak -configuration Debug build
```

### Shorter intervals for manual testing

Edit the scheme (*Product ▸ Scheme ▸ Edit Scheme ▸ Run ▸ Arguments*) and tick the pre-added arguments:

```
-EyeBreakWorkDuration 30
-EyeBreakBreakDuration 10
```

## Tests

All timer logic lives in the `EyeBreakCore` Swift package, which has no UI dependencies:

```bash
cd EyeBreakCore && swift test
```

In Xcode, ⌘U on the EyeBreak scheme should run the same tests: the shared scheme references the package test target. This hasn't been confirmed in Xcode yet.

## Architecture

See [docs/PHASE_1_ARCHITECTURE.md](docs/PHASE_1_ARCHITECTURE.md). In short:

| Component | Role |
|---|---|
| `TimerEngine` (core) | The single source of truth for the timer. It uses deadlines, so there's no drift, and handles pause, resume, skip, restart, sleep/wake and relaunch rules. Injectable clock. |
| `UserDefaultsTimerStateStore` (core) | Versioned JSON persistence of the timer state. |
| `AppCoordinator` | Owns the engine, one ticker task, persistence, notifications and the break window. Publishes display state to SwiftUI. |
| `NotificationManager` | Requests permission and posts or clears the single "time to rest" notification. |
| `BreakWindowManager` | One reusable, non-activating floating `NSPanel`. |
| `MenuBarView` / `BreakView` | SwiftUI UI. |

## Phase 1 status

Development so far happened in a Linux environment without Xcode, so verification is split:

| Area | Status |
|---|---|
| `EyeBreakCore` build (Swift 6.0.3, warnings as errors) | ✅ Built |
| Core unit tests: engine, transitions, sleep/wake, relaunch/persistence, configuration, countdown (80 tests) | ✅ All passing; also mutation-checked (deliberate bugs are caught) |
| `project.pbxproj`, scheme, entitlements, asset catalog | ✅ Parsed and cross-checked by a script (syntax, all object IDs resolve, no orphans). ⚠️ Not yet opened in Xcode |
| App target Swift (AppKit / SwiftUI / UserNotifications) | ⚠️ Syntax-checked only. **Not yet compiled.** |
| Every UI and end-to-end behaviour below | ⚠️ **Not yet run.** Needs a Mac |

### End-to-end checklist (on a Mac)

Use the shortened intervals above unless noted.

| # | Check | Expected |
|---|---|---|
| 1 | Build and run | Builds without errors. App launches |
| 2 | Menu bar | Eye icon appears. **No Dock icon**, not in ⌘-Tab |
| 3 | Open popover | Shows "Working", countdown ticking each second, Pause and Restart buttons |
| 4 | Close popover, wait for the work interval to end | Notification "EyeBreak — Time to rest" appears **and** the break card fades in at top-right without taking focus from your current app |
| 5 | Break card | Countdown 10→0 (20→0 with default durations), green ring, both instruction lines, Pause and Dismiss |
| 6 | Click Dismiss (or click the card, then press Esc) | Card hides. Popover still shows "Resting" counting down. After it reaches 0, a new work interval starts |
| 7 | Pause in the card, wait, then Resume | Countdown freezes, then continues from the same value |
| 8 | Popover during a break: Skip Break | Card and notification disappear. Fresh work interval |
| 9 | Popover: Restart mid-interval | Countdown resets to the full work duration |
| 10 | Pause in the popover, quit (⌘Q), relaunch | Restored **paused** at the same remaining time |
| 11 | Running: quit, relaunch within the interval | Same remaining time minus the time the app was closed |
| 12 | Quit, wait longer than the interval, relaunch | Fresh work interval. No instant break |
| 13 | Sleep the Mac (Apple menu ▸ Sleep) for 1+ minute, wake | Fresh work interval. No break fires on wake |
| 14 | Let the display sleep during a break, then wake | Break counts as taken. Fresh work interval |
| 15 | Deny notifications in System Settings, wait for a break | No notification, but the break card still appears. Popover shows "Notifications are off · Settings…" |
| 16 | Turn off "Show break window" | Breaks only notify. Turning it back on during a break shows the card |
| 17 | Spam Pause/Resume and Restart, open and close the popover repeatedly | Never more than one card. Countdown stays consistent |
| 18 | Activity Monitor during a long run | Memory flat, CPU ≈ 0% between ticks |
| 19 | VoiceOver on the popover and card | Buttons and countdown are announced meaningfully |
| 20 | Light/dark appearance | Both look right. Green accent in both |

## Known limitations (Phase 1)

- Durations aren't configurable in the UI (only via the test launch arguments).
- "Away" detection covers system sleep and display sleep. Idle-but-awake time and a locked screen without display sleep still count as screen time.
- If the app is quit and relaunched after an interval should have ended, it starts a fresh interval instead of an immediate break (deliberate; see the architecture doc).
- No launch-at-login yet.
- No app icon artwork (the asset catalog slots are empty).
