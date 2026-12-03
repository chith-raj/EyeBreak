import AppKit
import Observation
import os
@preconcurrency import UserNotifications

/// Wraps `UNUserNotificationCenter`. Failures are logged and swallowed: the
/// timer and the break window never depend on notifications.
@MainActor
@Observable
final class NotificationManager: NSObject {
    enum Permission: Equatable {
        case unknown
        case notDetermined
        case authorized
        case denied
    }

    private(set) var permission: Permission = .unknown

    /// Fixed identifier: posting again replaces the previous reminder instead of stacking duplicates.
    static let breakReminderIdentifier = "dev.eyebreak.break-reminder"
    static let title = "EyeBreak — Time to rest"
    static let body = "Look at something approximately 20 feet away for 20 seconds."

    private let log = Logger(subsystem: "dev.eyebreak.EyeBreak", category: "notifications")

    /// Looked up on each use rather than stored, so it is never shared across
    /// isolation domains (Swift 6 strict concurrency).
    private var center: UNUserNotificationCenter { .current() }

    /// Sets the delegate and asks for permission the first time only.
    func configure() {
        center.delegate = self
        Task {
            await refreshPermission()
            if permission == .notDetermined {
                await requestAuthorization()
            }
        }
    }

    func refreshPermission() async {
        let settings = await center.notificationSettings()
        permission = switch settings.authorizationStatus {
        case .authorized, .provisional: .authorized
        case .denied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }

    func requestAuthorization() async {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            log.info("Notification authorization granted: \(granted)")
        } catch {
            log.error("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
        }
        await refreshPermission()
    }

    /// Posts the "time to rest" notification if permitted. Never throws.
    func postBreakReminder() {
        Task {
            await refreshPermission()
            guard permission == .authorized else {
                log.info("Skipping break notification: not authorized")
                return
            }
            let content = UNMutableNotificationContent()
            content.title = Self.title
            content.body = Self.body
            content.sound = .default
            let request = UNNotificationRequest(identifier: Self.breakReminderIdentifier, content: content, trigger: nil)
            do {
                try await center.add(request)
            } catch {
                log.error("Posting break notification failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Removes the reminder from Notification Center once the break is over.
    func clearBreakReminder() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.breakReminderIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.breakReminderIdentifier])
    }

    /// Opens System Settings ▸ Notifications (used when permission was denied).
    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        let urls = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)",
            "x-apple.systempreferences:com.apple.preference.notifications",
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }
}

extension NotificationManager: UNUserNotificationCenterDelegate {
    /// Show the banner even when EyeBreak is the active app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}
