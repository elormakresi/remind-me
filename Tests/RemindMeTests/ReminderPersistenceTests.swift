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
            dueAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        try persistence.save([reminder])

        XCTAssertEqual(try persistence.load(), [reminder])
    }
}
