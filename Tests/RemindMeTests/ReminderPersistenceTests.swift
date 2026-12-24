import Foundation
import XCTest
@testable import RemindMe

final class ReminderPersistenceTests: XCTestCase {
    func testMissingFileLoadsAsEmptyAndSavedRemindersRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = ReminderPersistence(fileURL: directory.appendingPathComponent("Reminders.json"))

        XCTAssertTrue(try persistence.load().isEmpty)

        let reminder = Reminder(
            title: "Call home",
            note: "Ask about Sunday",
            dueAt: Date(timeIntervalSince1970: 1_800_000_000),
            repeatsUntilCompleted: false,
            repeatInterval: .oneHour
        )
        try persistence.save([reminder])

        XCTAssertEqual(try persistence.load(), [reminder])
    }

    func testLegacyReminderDefaultsToRepeatingEveryFifteenMinutes() throws {
        let data = Data(
            """
            {
              "id": "A70C3412-94A5-4DBA-9123-90454171E413",
              "title": "Call home",
              "note": "",
              "dueAt": 0,
              "isCompleted": false,
              "createdAt": 0
            }
            """.utf8
        )

        let reminder = try JSONDecoder().decode(Reminder.self, from: data)

        XCTAssertTrue(reminder.repeatsUntilCompleted)
        XCTAssertEqual(reminder.repeatInterval, .fifteenMinutes)
    }
}
