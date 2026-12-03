import EyeBreakCore
import SwiftUI

/// The icon shown in the menu bar.
struct MenuBarLabel: View {
    let coordinator: AppCoordinator

    var body: some View {
        // Reads only phase and isRunning, so it is not re-rendered every second.
        Image(systemName: symbol)
            .accessibilityLabel(accessibilityText)
    }

    private var symbol: String {
        if !coordinator.isRunning { return "eye.slash" }
        return coordinator.phase == .resting ? "eye.fill" : "eye"
    }

    private var accessibilityText: String {
        if !coordinator.isRunning { return "EyeBreak, paused" }
        return coordinator.phase == .resting ? "EyeBreak, break in progress" : "EyeBreak"
    }
}

/// The menu-bar popover.
struct MenuBarView: View {
    let coordinator: AppCoordinator

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            countdown
            controls
            Divider()
            settings
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 290)
        .tint(Theme.accent)
        .task {
            await coordinator.notifications.refreshPermission()
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "eye")
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("EyeBreak")
                .font(.headline)
            Spacer()
            statusBadge
        }
    }

    private var statusBadge: some View {
        Text(statusText)
            .font(.caption.weight(.medium))
            .foregroundStyle(coordinator.isRunning ? Theme.accent : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background((coordinator.isRunning ? Theme.accent.opacity(0.15) : Color.secondary.opacity(0.12)), in: Capsule())
            .accessibilityLabel("Status: \(statusText)")
    }

    private var statusText: String {
        if coordinator.isIdle { return "Not started" }
        let phase = coordinator.phase == .working ? "Working" : "Resting"
        return coordinator.isRunning ? phase : "\(phase) · Paused"
    }

    private var countdown: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Countdown.clockString(coordinator.remainingSeconds))
                .font(.system(size: 40, weight: .light, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: coordinator.remainingSeconds)
            Text(caption)
                .font(.callout)
                .foregroundStyle(.secondary)
            ProgressView(value: coordinator.fractionRemaining)
                .progressViewStyle(.linear)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue("\(Theme.spokenDuration(seconds: coordinator.remainingSeconds)) remaining")
    }

    private var caption: String {
        switch coordinator.phase {
        case .working: "until your next eye break"
        case .resting: "Look about 20 feet away"
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button {
                coordinator.togglePause()
            } label: {
                Label(primaryTitle, systemImage: coordinator.isRunning ? "pause.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)

            if coordinator.phase == .resting {
                Button {
                    coordinator.skipBreak()
                } label: {
                    Label("Skip Break", systemImage: "forward.end.fill")
                        .frame(maxWidth: .infinity)
                }
                .keyboardShortcut("s")
                .accessibilityHint("Ends the break and starts a new 20-minute interval")
            }

            Button {
                coordinator.restart()
            } label: {
                Label("Restart", systemImage: "arrow.counterclockwise")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut("r")
            .help("Restart the 20-minute interval (⌘R)")
            .accessibilityLabel("Restart")
            .accessibilityHint("Starts a new 20-minute interval")
        }
        .controlSize(.large)
    }

    private var primaryTitle: String {
        if coordinator.isRunning { return "Pause" }
        return coordinator.isIdle ? "Start" : "Resume"
    }

    @ViewBuilder
    private var settings: some View {
        Toggle("Show break window", isOn: Binding(
            get: { coordinator.showsBreakWindow },
            set: { coordinator.setShowsBreakWindow($0) }
        ))
            .toggleStyle(.switch)
            .controlSize(.small)

        switch coordinator.notifications.permission {
        case .denied:
            HStack {
                Label("Notifications are off", systemImage: "bell.slash")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Settings…") {
                    coordinator.notifications.openSystemSettings()
                }
                .controlSize(.small)
            }
        case .notDetermined:
            HStack {
                Label("Notifications not enabled", systemImage: "bell")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Enable") {
                    Task { await coordinator.notifications.requestAuthorization() }
                }
                .controlSize(.small)
            }
        case .authorized, .unknown:
            EmptyView()
        }
    }

    private var footer: some View {
        HStack {
            Text("20-20-20 rule")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Spacer()
            Button("Quit EyeBreak") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
    }
}
