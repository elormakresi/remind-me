import Foundation
import UserNotifications

@MainActor
public protocol ReminderNotificationScheduling {
    func schedule(_ reminder: Reminder) async throws -> ReminderNotificationScheduleResult
    func cancel(id: UUID) async throws
}

public struct ReminderNotificationScheduleResult: Equatable {
    public let requestedFollowUpCount: Int
    public let scheduledFollowUpCount: Int
    public let evictedReminderIDs: [UUID]
    public let deliveryWarning: String?

    public init(
        requestedFollowUpCount: Int,
        scheduledFollowUpCount: Int,
        evictedReminderIDs: [UUID] = [],
        deliveryWarning: String? = nil
    ) {
        self.requestedFollowUpCount = requestedFollowUpCount
        self.scheduledFollowUpCount = scheduledFollowUpCount
        self.evictedReminderIDs = evictedReminderIDs
        self.deliveryWarning = deliveryWarning
    }

    public var warning: String? {
        var warnings = deliveryWarning.map { [$0] } ?? []
        if scheduledFollowUpCount < requestedFollowUpCount {
            warnings.append(
                "iOS queued \(scheduledFollowUpCount) of \(requestedFollowUpCount) follow-up notifications because of its 64-pending-notification limit. The queue stops when it runs out."
            )
        }
        return warnings.isEmpty ? nil : warnings.joined(separator: " ")
    }
}

public enum ReminderNotificationError: LocalizedError {
    case permissionDenied
    case invalidDate
    case pendingNotificationLimitReached

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Notifications are turned off. The reminder is saved, but iOS will not alert you. Enable notifications for this app in Settings."
        case .invalidDate:
            return "Choose a reminder time in the future."
        case .pendingNotificationLimitReached:
            return "iOS has reached its 64-pending-notification limit, so this reminder could not be scheduled. Complete or remove other reminders, then save again."
        }
    }
}

enum ReminderNotificationPlan {
    static let defaultFollowUpCount = 3
    static let maximumFollowUpCount = 63

    static func followUpDates(
        for reminder: Reminder,
        count: Int,
        calendar: Calendar = .current
    ) -> [Date] {
        guard count > 0 else { return [] }
        let boundedCount = min(count, maximumFollowUpCount)
        return (1...boundedCount).compactMap { index in
            calendar.date(
                byAdding: .minute,
                value: reminder.repeatInterval.rawValue * index,
                to: reminder.dueAt
            )
        }
    }

    static func escalationDate(
        for reminder: Reminder,
        after followUpCount: Int,
        calendar: Calendar = .current
    ) -> Date {
        let intervalCount = followUpCount + 1
        return calendar.date(
            byAdding: .minute,
            value: reminder.repeatInterval.rawValue * intervalCount,
            to: reminder.dueAt
        ) ?? reminder.dueAt.addingTimeInterval(
            TimeInterval(reminder.repeatInterval.rawValue * intervalCount * 60)
        )
    }
}

@MainActor
public final class LocalReminderNotifications: ReminderNotificationScheduling {
    private static let maximumPendingNotificationCount = 64
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func schedule(_ reminder: Reminder) async throws -> ReminderNotificationScheduleResult {
        try await schedule(reminder, followUpCountLimit: ReminderNotificationPlan.maximumFollowUpCount)
    }

    func schedule(
        _ reminder: Reminder,
        followUpCountLimit: Int
    ) async throws -> ReminderNotificationScheduleResult {
        guard reminder.dueAt > Date() else {
            throw ReminderNotificationError.invalidDate
        }

        try await cancel(id: reminder.id)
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

        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.note.isEmpty ? "A reminder you saved is due." : reminder.note
        content.sound = .default

        var pending = await center.pendingNotificationRequests()
        var evictedFollowUpIDs: [String] = []
        let followUps = pending
            .filter { Self.followUpIndex(in: $0.identifier) != nil }
            .sorted {
                Self.followUpIndex(in: $0.identifier, default: 0) >
                    Self.followUpIndex(in: $1.identifier, default: 0)
            }
        for request in followUps where pending.count - evictedFollowUpIDs.count >= Self.maximumPendingNotificationCount {
            evictedFollowUpIDs.append(request.identifier)
        }
        if !evictedFollowUpIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: evictedFollowUpIDs)
            pending.removeAll { evictedFollowUpIDs.contains($0.identifier) }
        }
        guard pending.count < Self.maximumPendingNotificationCount else {
            throw ReminderNotificationError.pendingNotificationLimitReached
        }

        try await center.add(makeRequest(
            identifier: reminder.id.uuidString,
            content: content,
            date: reminder.dueAt
        ))

        let requestedFollowUpCount = min(
            max(followUpCountLimit, 0),
            ReminderNotificationPlan.maximumFollowUpCount
        )
        let availableSlots = max(0, Self.maximumPendingNotificationCount - pending.count - 1)
        let scheduledFollowUpCount = min(requestedFollowUpCount, availableSlots)
        let followUpDates = ReminderNotificationPlan.followUpDates(
            for: reminder,
            count: scheduledFollowUpCount
        )
        for (index, date) in followUpDates.enumerated() {
            try await center.add(makeRequest(
                identifier: "\(reminder.id.uuidString).followup.\(index + 1)",
                content: content,
                date: date
            ))
        }

        return ReminderNotificationScheduleResult(
            requestedFollowUpCount: requestedFollowUpCount,
            scheduledFollowUpCount: scheduledFollowUpCount,
            evictedReminderIDs: Set(evictedFollowUpIDs.compactMap(Self.reminderID(from:))).sorted {
                $0.uuidString < $1.uuidString
            }
        )
    }

    public func cancel(id: UUID) async throws {
        let prefix = "\(id.uuidString).followup."
        let identifiers = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0 == id.uuidString || $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    private func makeRequest(
        identifier: String,
        content: UNNotificationContent,
        date: Date
    ) -> UNNotificationRequest {
        var components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: date
        )
        components.timeZone = Calendar.current.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    private static func followUpIndex(in identifier: String) -> Int? {
        guard let range = identifier.range(of: ".followup.") else { return nil }
        return Int(identifier[range.upperBound...])
    }

    private static func followUpIndex(in identifier: String, default fallback: Int) -> Int {
        followUpIndex(in: identifier) ?? fallback
    }

    private static func reminderID(from identifier: String) -> UUID? {
        guard let range = identifier.range(of: ".followup.") else { return nil }
        return UUID(uuidString: String(identifier[..<range.lowerBound]))
    }
}
