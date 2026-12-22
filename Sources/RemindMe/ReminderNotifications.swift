import Foundation
import UserNotifications

@MainActor
public protocol ReminderNotificationScheduling {
    func schedule(_ reminder: Reminder) async throws
    func cancel(id: UUID) async throws
}

public enum ReminderNotificationError: LocalizedError {
    case permissionDenied
    case invalidDate

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Notifications are turned off. The reminder is saved, but iOS will not alert you. Enable notifications for this app in Settings."
        case .invalidDate:
            return "Choose a reminder time in the future."
        }
    }
}

@MainActor
public final class LocalReminderNotifications: ReminderNotificationScheduling {
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func schedule(_ reminder: Reminder) async throws {
        center.removePendingNotificationRequests(withIdentifiers: [reminder.id.uuidString])
        guard reminder.dueAt > Date() else {
            throw ReminderNotificationError.invalidDate
        }

        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else {
                throw ReminderNotificationError.permissionDenied
            }
        case .authorized, .provisional, .ephemeral:
            break
        case .denied:
            throw ReminderNotificationError.permissionDenied
        @unknown default:
            throw ReminderNotificationError.permissionDenied
        }

        var components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: reminder.dueAt
        )
        components.timeZone = Calendar.current.timeZone

        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.note.isEmpty ? "A reminder you saved is due." : reminder.note
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: reminder.id.uuidString,
            content: content,
            trigger: trigger
        )
        try await center.add(request)
    }

    public func cancel(id: UUID) async throws {
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }
}
