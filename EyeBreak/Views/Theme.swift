import SwiftUI

enum Theme {
    /// Soft green from the asset catalog (separate light and dark variants).
    /// Used explicitly because macOS replaces an app's accent colour with the
    /// user's system accent unless they choose "Multicolor".
    static let accent = Color("AccentColor")
    static let cornerRadius: CGFloat = 18

    /// "19 minutes, 59 seconds" — for VoiceOver.
    static func spokenDuration(seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}
