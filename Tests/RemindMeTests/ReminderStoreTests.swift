import XCTest
@testable import RemindMe

@MainActor
final class ReminderStoreTests: XCTestCase {
    func testSaveCompleteAndDeleteKeepNotificationsInSync() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = ReminderPersistence(fileURL: directory.appendingPathComponent("Reminders.json"))
        let scheduler = RecordingNotificationScheduler()
        let store = try ReminderStore(persistence: persistence, notifications: scheduler)
        let reminder = Reminder(title: "Bring the parcel inside", dueAt: Date().addingTimeInterval(3_600))

        try await store.save(reminder)
        XCTAssertEqual(store.reminders, [reminder])
        XCTAssertEqual(scheduler.scheduledIDs, [reminder.id])

        try await store.setCompleted(reminder, isCompleted: true)
        XCTAssertTrue(store.reminders[0].isCompleted)
        XCTAssertEqual(scheduler.cancelledIDs, [reminder.id])

        try await store.delete(reminder)
        XCTAssertTrue(store.reminders.isEmpty)
        XCTAssertEqual(try persistence.load(), [])
    }

    func testNotificationFailureDoesNotDiscardSavedReminder() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = ReminderPersistence(fileURL: directory.appendingPathComponent("Reminders.json"))
        let scheduler = RecordingNotificationScheduler(shouldFail: true)
        let store = try ReminderStore(persistence: persistence, notifications: scheduler)
        let reminder = Reminder(title: "Check in", dueAt: Date().addingTimeInterval(3_600))

        try await store.save(reminder)

        XCTAssertEqual(store.reminders, [reminder])
        XCTAssertNotNil(store.notificationIssue)
        XCTAssertEqual(try persistence.load(), [reminder])
    }

    func testSuccessfulScheduleDoesNotHideAnotherRemindersFailure() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = ReminderPersistence(fileURL: directory.appendingPathComponent("Reminders.json"))
        let scheduler = RecordingNotificationScheduler(shouldFail: true)
        let store = try ReminderStore(persistence: persistence, notifications: scheduler)
        let failedReminder = Reminder(title: "First", dueAt: Date().addingTimeInterval(3_600))
        let scheduledReminder = Reminder(title: "Second", dueAt: Date().addingTimeInterval(7_200))

        try await store.save(failedReminder)
        scheduler.shouldFail = false
        try await store.save(scheduledReminder)

        XCTAssertNotNil(store.notificationIssues[failedReminder.id])
        XCTAssertNil(store.notificationIssues[scheduledReminder.id])
    }

    func testLimitedFollowUpSchedulingIsShownAsNotificationIssue() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = ReminderPersistence(fileURL: directory.appendingPathComponent("Reminders.json"))
        let scheduler = RecordingNotificationScheduler()
        scheduler.scheduleResult = ReminderNotificationScheduleResult(
            requestedFollowUpCount: 63,
            scheduledFollowUpCount: 2
        )
        let store = try ReminderStore(persistence: persistence, notifications: scheduler)
        let reminder = Reminder(title: "Check in", dueAt: Date().addingTimeInterval(3_600))

        try await store.save(reminder)

        XCTAssertEqual(
            store.notificationIssues[reminder.id],
            "iOS queued 2 of 63 follow-up notifications because of its 64-pending-notification limit. The queue stops when it runs out."
        )
    }

    func testEvictedFollowUpsAreReportedForOtherReminders() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = ReminderPersistence(fileURL: directory.appendingPathComponent("Reminders.json"))
        let scheduler = RecordingNotificationScheduler()
        let store = try ReminderStore(persistence: persistence, notifications: scheduler)
        let existingReminder = Reminder(title: "First", dueAt: Date().addingTimeInterval(3_600))
        let newReminder = Reminder(title: "Second", dueAt: Date().addingTimeInterval(7_200))
        try await store.save(existingReminder)
        scheduler.scheduleResult = ReminderNotificationScheduleResult(
            requestedFollowUpCount: 63,
            scheduledFollowUpCount: 63,
            evictedReminderIDs: [existingReminder.id]
        )

        try await store.save(newReminder)

        XCTAssertEqual(
            store.notificationIssues[existingReminder.id],
            "iOS's 64-pending-notification limit shortened this reminder's queued follow-ups."
        )
    }
}

@MainActor
private final class RecordingNotificationScheduler: ReminderNotificationScheduling {
    private(set) var scheduledIDs: [UUID] = []
    private(set) var cancelledIDs: [UUID] = []
    var shouldFail: Bool
    var scheduleResult = ReminderNotificationScheduleResult(
        requestedFollowUpCount: 63,
        scheduledFollowUpCount: 63
    )

    init(shouldFail: Bool = false) {
        self.shouldFail = shouldFail
    }

    func schedule(_ reminder: Reminder) async throws -> ReminderNotificationScheduleResult {
        if shouldFail {
            throw TestError.schedulingFailed
        }
        scheduledIDs.append(reminder.id)
        return scheduleResult
    }

    func cancel(id: UUID) async throws {
        cancelledIDs.append(id)
    }
}

private enum TestError: Error {
    case schedulingFailed
}
