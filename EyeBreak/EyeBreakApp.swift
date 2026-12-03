import AppKit
import SwiftUI

@main
struct EyeBreakApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // A menu-bar-only app: no WindowGroup, and LSUIElement = YES in the
        // generated Info.plist keeps it out of the Dock and the app switcher.
        MenuBarExtra {
            MenuBarView(coordinator: appDelegate.coordinator)
        } label: {
            MenuBarLabel(coordinator: appDelegate.coordinator)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Owns the coordinator for the whole run of the app, so the timer never
/// depends on the popover being open.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) lazy var coordinator = AppCoordinator()

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.launch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.prepareForTermination()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
