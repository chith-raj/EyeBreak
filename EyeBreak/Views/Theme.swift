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
    static let cornerRadius: CGFloat = 18

    /// "19 minutes, 59 seconds" — for VoiceOver.
    static func spokenDuration(seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}
