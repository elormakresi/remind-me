import XCTest
@testable import RemindMe

final class ReminderTests: XCTestCase {
    func testReminderTrimsTitleAndPreservesNote() {
        let dueAt = Date(timeIntervalSince1970: 1_800_000_000)
        let reminder = Reminder(title: "  Pick up milk \n", note: "After work", dueAt: dueAt)

        XCTAssertEqual(reminder.title, "Pick up milk")
        XCTAssertEqual(reminder.note, "After work")
        XCTAssertEqual(reminder.dueAt, dueAt)
    }

    func testQuickAddPresetsUseRequestedIntervals() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 22, hour: 10, minute: 30
        )))

        let oneHour = ReminderTimePreset.inOneHour.date(from: now, calendar: calendar)
        let tomorrow = ReminderTimePreset.tomorrowMorning.date(from: now, calendar: calendar)
        let nextWeek = ReminderTimePreset.nextWeek.date(from: now, calendar: calendar)

        XCTAssertEqual(oneHour, now.addingTimeInterval(3_600))
        XCTAssertEqual(calendar.component(.day, from: tomorrow), 23)
        XCTAssertEqual(calendar.component(.hour, from: tomorrow), 9)
        XCTAssertEqual(calendar.component(.day, from: nextWeek), 29)
        XCTAssertEqual(calendar.component(.hour, from: nextWeek), 9)
    }

    func testFollowUpDatesUseSelectedIntervalAndRespectSystemLimit() {
        let dueAt = Date(timeIntervalSince1970: 1_800_000_000)
        let reminder = Reminder(
            title: "Send the note",
            dueAt: dueAt,
            repeatInterval: .thirtyMinutes
        )

        let dates = ReminderNotificationPlan.followUpDates(for: reminder, count: 2)

        XCTAssertEqual(dates, [
            dueAt.addingTimeInterval(1_800),
            dueAt.addingTimeInterval(3_600)
        ])

        let maximumDates = ReminderNotificationPlan.followUpDates(for: reminder, count: 100)
        XCTAssertEqual(maximumDates.count, ReminderNotificationPlan.maximumFollowUpCount)
        XCTAssertEqual(ReminderNotificationPlan.defaultFollowUpCount, 3)
        XCTAssertEqual(
            ReminderNotificationPlan.escalationDate(for: reminder, after: 3),
            dueAt.addingTimeInterval(7_200)
        )
    }
}
