import Foundation
import SwiftUI

@MainActor
public final class ReminderStore: ObservableObject {
    @Published public private(set) var reminders: [Reminder]
    @Published public private(set) var notificationIssues: [UUID: String] = [:]

    public var notificationIssue: String? {
        notificationIssues.values.first
    }

    private let persistence: ReminderPersistence
    private let notifications: any ReminderNotificationScheduling

    public init(
        persistence: ReminderPersistence,
        notifications: any ReminderNotificationScheduling
    ) throws {
        self.persistence = persistence
        self.notifications = notifications
        self.reminders = try persistence.load()
    }

    public convenience init(persistence: ReminderPersistence) throws {
        try self.init(persistence: persistence, notifications: PlatformReminderNotifications())
    }

    public static func makeDefault() throws -> ReminderStore {
        try ReminderStore(persistence: .default())
    }

    public func save(_ reminder: Reminder) async throws {
        guard !reminder.title.isEmpty else {
            throw ReminderStoreError.emptyTitle
        }
        guard reminder.isCompleted || reminder.dueAt > Date() else {
            throw ReminderNotificationError.invalidDate
        }

        var updated = reminders
        if let index = updated.firstIndex(where: { $0.id == reminder.id }) {
            updated[index] = reminder
        } else {
            updated.append(reminder)
        }
        try persistence.save(updated)
        reminders = updated
        await updateNotification(for: reminder)
    }

    public func delete(_ reminder: Reminder) async throws {
        let updated = reminders.filter { $0.id != reminder.id }
        try persistence.save(updated)
        reminders = updated
        do {
            try await notifications.cancel(id: reminder.id)
            notificationIssues[reminder.id] = nil
        } catch {
            notificationIssues[reminder.id] =
                "Reminder deleted, but its pending notification could not be removed: \(error.localizedDescription)"
        }
    }

    public func setCompleted(_ reminder: Reminder, isCompleted: Bool) async throws {
        var updated = reminder
        updated.isCompleted = isCompleted
        try await save(updated)
    }

    public func snooze(_ reminder: Reminder) async throws {
        var updated = reminder
        updated.dueAt = max(reminder.dueAt, Date()).addingTimeInterval(3_600)
        try await save(updated)
    }

    private func updateNotification(for reminder: Reminder) async {
        do {
            if reminder.isCompleted {
                try await notifications.cancel(id: reminder.id)
                notificationIssues[reminder.id] = nil
            } else {
                let result = try await notifications.schedule(reminder)
                for evictedReminderID in result.evictedReminderIDs {
                    notificationIssues[evictedReminderID] =
                        "iOS's 64-pending-notification limit shortened this reminder's queued follow-ups."
                }
                notificationIssues[reminder.id] = result.warning
            }
        } catch {
            notificationIssues[reminder.id] = error.localizedDescription
        }
    }
}

public enum ReminderStoreError: LocalizedError {
    case emptyTitle

    public var errorDescription: String? {
        "Enter something to remember."
    }
}
