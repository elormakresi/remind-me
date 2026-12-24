import Foundation
import UserNotifications

#if canImport(AlarmKit)
import AlarmKit
import SwiftUI
#endif

@MainActor
public final class PlatformReminderNotifications: ReminderNotificationScheduling {
    private let localNotifications: LocalReminderNotifications

    public init(center: UNUserNotificationCenter = .current()) {
        localNotifications = LocalReminderNotifications(center: center)
    }

    public func schedule(_ reminder: Reminder) async throws -> ReminderNotificationScheduleResult {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return try await scheduleWithAlarmKit(reminder)
        }
        #endif
        return try await localNotifications.schedule(reminder)
    }

    public func cancel(id: UUID) async throws {
        var failures: [String] = []
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            do {
                try cancelAlarm(id: id)
            } catch {
                failures.append("Alarm: \(error.localizedDescription)")
            }
        }
        #endif
        do {
            try await localNotifications.cancel(id: id)
        } catch {
            failures.append("Notification: \(error.localizedDescription)")
        }
        if !failures.isEmpty {
            throw ReminderNotificationCancellationError(details: failures.joined(separator: " "))
        }
    }

    #if canImport(AlarmKit)
    @available(iOS 26.0, *)
    private func scheduleWithAlarmKit(
        _ reminder: Reminder
    ) async throws -> ReminderNotificationScheduleResult {
        let manager = AlarmManager.shared
        let authorization: AlarmManager.AuthorizationState
        do {
            switch manager.authorizationState {
            case .authorized:
                authorization = .authorized
            case .denied:
                authorization = .denied
            case .notDetermined:
                authorization = try await manager.requestAuthorization()
            @unknown default:
                authorization = .denied
            }
        } catch {
            return try await scheduleLocalFallback(
                reminder,
                reason: "AlarmKit authorization failed; using local notifications instead: \(error.localizedDescription)"
            )
        }

        if authorization == .denied {
            let priorAlarmWarning: String
            do {
                try cancelAlarm(id: reminder.id)
                priorAlarmWarning = ""
            } catch {
                priorAlarmWarning = " A previous AlarmKit alarm could not be cleared: \(error.localizedDescription)"
            }
            return try await scheduleLocalFallback(
                reminder,
                reason: "AlarmKit access was denied; using local notifications instead.\(priorAlarmWarning)"
            )
        }

        do {
            try cancelAlarm(id: reminder.id)
        } catch {
            return try await scheduleLocalFallback(
                reminder,
                reason: "A previous AlarmKit alarm could not be cleared; using local notifications instead: \(error.localizedDescription)"
            )
        }

        let localResult: ReminderNotificationScheduleResult
        do {
            localResult = try await localNotifications.schedule(
                reminder,
                followUpCountLimit: ReminderNotificationPlan.defaultFollowUpCount
            )
        } catch let notificationError {
            do {
                try await localNotifications.cancel(id: reminder.id)
                try await scheduleAlarm(for: reminder, at: reminder.dueAt)
                return ReminderNotificationScheduleResult(
                    requestedFollowUpCount: ReminderNotificationPlan.defaultFollowUpCount,
                    scheduledFollowUpCount: 0,
                    deliveryWarning: "Local notifications could not be queued, so an AlarmKit alarm was set for the original due time instead: \(notificationError.localizedDescription)"
                )
            } catch let alarmError {
                do {
                    return try await scheduleLocalFallback(
                        reminder,
                        reason: "AlarmKit could not schedule a due-time alarm after local notifications failed: \(alarmError.localizedDescription)"
                    )
                } catch let fallbackError {
                    throw ReminderNotificationFallbackError(
                        details: "Local notification scheduling failed: \(notificationError.localizedDescription) AlarmKit due-alarm scheduling failed: \(alarmError.localizedDescription) Local fallback failed: \(fallbackError.localizedDescription)"
                    )
                }
            }
        }

        guard localResult.scheduledFollowUpCount == ReminderNotificationPlan.defaultFollowUpCount else {
            return try await scheduleLocalFallback(
                reminder,
                reason: "The iOS notification queue could not hold all three follow-ups, so AlarmKit escalation was not scheduled."
            )
        }

        let escalationDate = ReminderNotificationPlan.escalationDate(
            for: reminder,
            after: localResult.scheduledFollowUpCount
        )
        do {
            try await scheduleAlarm(for: reminder, at: escalationDate)
            return localResult
        } catch {
            return try await scheduleLocalFallback(
                reminder,
                reason: "AlarmKit could not schedule the escalation alarm; local notifications will continue instead: \(error.localizedDescription)"
            )
        }
    }

    @available(iOS 26.0, *)
    private func scheduleAlarm(for reminder: Reminder, at date: Date) async throws {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: reminder.title),
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
        )
        let attributes = AlarmAttributes<ReminderAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: nil,
            tintColor: .orange
        )
        let configuration = AlarmManager.AlarmConfiguration.alarm(
            schedule: .fixed(date),
            attributes: attributes,
            sound: .default
        )
        _ = try await AlarmManager.shared.schedule(id: reminder.id, configuration: configuration)
    }

    @available(iOS 26.0, *)
    private func scheduleLocalFallback(
        _ reminder: Reminder,
        reason: String
    ) async throws -> ReminderNotificationScheduleResult {
        let result: ReminderNotificationScheduleResult
        do {
            result = try await localNotifications.schedule(reminder)
        } catch {
            throw ReminderNotificationFallbackError(
                details: "\(reason) The local notification fallback also failed: \(error.localizedDescription)"
            )
        }
        return ReminderNotificationScheduleResult(
            requestedFollowUpCount: result.requestedFollowUpCount,
            scheduledFollowUpCount: result.scheduledFollowUpCount,
            evictedReminderIDs: result.evictedReminderIDs,
            deliveryWarning: reason
        )
    }

    @available(iOS 26.0, *)
    private func cancelAlarm(id: UUID) throws {
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else { return }
        guard let alarm = try manager.alarms.first(where: { $0.id == id }) else { return }
        if alarm.state == .alerting {
            try manager.stop(id: id)
        }
        if try manager.alarms.contains(where: { $0.id == id }) {
            try manager.cancel(id: id)
        }
    }
    #endif
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
private struct ReminderAlarmMetadata: AlarmMetadata, Codable, Hashable, Sendable {}
#endif

public struct ReminderNotificationCancellationError: LocalizedError {
    public let details: String

    public var errorDescription: String? {
        "The reminder was updated, but some alerts could not be stopped. \(details)"
    }
}

public struct ReminderNotificationFallbackError: LocalizedError {
    public let details: String

    public var errorDescription: String? {
        "AlarmKit could not be used and the local notification fallback failed. \(details)"
    }
}
