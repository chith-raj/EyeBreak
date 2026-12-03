import EyeBreakCore
import SwiftUI

/// Content of the floating break window.
struct BreakView: View {
    let coordinator: AppCoordinator

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var seconds: Int { coordinator.phase == .resting ? coordinator.remainingSeconds : 0 }
    private var isPaused: Bool { !coordinator.isRunning }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            HStack(alignment: .center, spacing: 18) {
                countdownRing
                VStack(alignment: .leading, spacing: 6) {
                    Text("Give your eyes a little rest.")
                        .font(.title3.weight(.semibold))
                    Text("Look at something approximately 20 feet away.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button {
                    coordinator.togglePause()
                } label: {
                    Label(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill")
                        .frame(minWidth: 88)
                }
                .buttonStyle(AccentButtonStyle())
                .accessibilityHint(isPaused ? "Continues the break countdown" : "Pauses the break countdown")

                Spacer()

                Button("Dismiss") {
                    coordinator.dismissBreakWindow()
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityHint("Hides this window. The break keeps counting down.")
            }
            .controlSize(.large)
        }
        .padding(20)
        .frame(width: 380)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .tint(Theme.accent)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "eye")
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("EyeBreak")
                .font(.headline)
            Spacer()
            if isPaused {
                Text("Paused")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
            }
        }
    }

    private var countdownRing: some View {
        ZStack {
            Circle()
                .stroke(Theme.accent.opacity(0.18), lineWidth: 6)
            Circle()
                .trim(from: 0, to: coordinator.phase == .resting ? coordinator.fractionRemaining : 0)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                Text("\(seconds)")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                Text("sec")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 78, height: 78)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: seconds)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Break countdown")
        .accessibilityValue("\(Theme.spokenDuration(seconds: seconds)) remaining\(isPaused ? ", paused" : "")")
    }
}
