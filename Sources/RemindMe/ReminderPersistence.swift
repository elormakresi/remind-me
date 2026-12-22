import Foundation

public enum ReminderPersistenceError: Error {
    case documentsDirectoryUnavailable
}

public struct ReminderPersistence {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static func `default`() throws -> ReminderPersistence {
        guard let documentsDirectory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else {
            throw ReminderPersistenceError.documentsDirectoryUnavailable
        }
        return ReminderPersistence(fileURL: documentsDirectory.appendingPathComponent("Reminders.json"))
    }

    public func load() throws -> [Reminder] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([Reminder].self, from: data)
    }

    public func save(_ reminders: [Reminder]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(reminders).write(to: fileURL, options: .atomic)
    }
}
