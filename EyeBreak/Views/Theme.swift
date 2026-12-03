import AppKit
import SwiftUI

enum Theme {
    /// Soft green with light and dark variants. Defined in code (not only in
    /// the asset catalog) so builds without Xcode get it too, and used
    /// explicitly because macOS replaces an app's accent colour with the
    /// user's system accent unless they choose "Multicolor".
    static let accent = Color(nsColor: NSColor(name: "EyeBreakAccent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.486, green: 0.800, blue: 0.608, alpha: 1)
            : NSColor(srgbRed: 0.341, green: 0.651, blue: 0.478, alpha: 1)
    })
    /// Darker/brighter green for text on a pale-green background (readable in both appearances).
    static let accentStrong = Color(nsColor: NSColor(name: "EyeBreakAccentStrong") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.553, green: 0.851, blue: 0.663, alpha: 1)
            : NSColor(srgbRed: 0.165, green: 0.459, blue: 0.298, alpha: 1)
    })

    static let cornerRadius: CGFloat = 18

    /// "19 minutes, 59 seconds" — for VoiceOver.
    static func spokenDuration(seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}

/// A thin soft-green progress bar. Drawn by hand because the system
/// `ProgressView` follows the user's accent colour and ignores `.tint` here.
struct AccentProgressBar: View {
    let fraction: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.accent.opacity(0.2))
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: geometry.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: 6)
        .animation(reduceMotion ? nil : .linear(duration: 0.3), value: fraction)
        .accessibilityHidden(true)
    }
}

/// Primary action button: pale-green fill with dark-green label (light mode)
/// or light-green label (dark mode). Independent of the system accent colour.
struct AccentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.accentStrong)
            .padding(.vertical, 7)
            .padding(.horizontal, 12)
            .background(
                Theme.accent.opacity(configuration.isPressed ? 0.34 : 0.22),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(isEnabled ? 1 : 0.5)
    }
}
