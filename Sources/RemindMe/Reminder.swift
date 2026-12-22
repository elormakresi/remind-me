import Foundation

public struct Reminder: Codable, Equatable, Identifiable {
    public let id: UUID
    public var title: String
    public var note: String
    public var dueAt: Date
    public var isCompleted: Bool
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        note: String = "",
        dueAt: Date,
        isCompleted: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = note
        self.dueAt = dueAt
        self.isCompleted = isCompleted
        self.createdAt = createdAt
    }
}

public enum ReminderTimePreset: String, CaseIterable, Identifiable {
    case inOneHour
    case tomorrowMorning
    case nextWeek

    public var id: Self { self }

    public var title: String {
        switch self {
        case .inOneHour: return "In 1 hour"
        case .tomorrowMorning: return "Tomorrow, 9 AM"
        case .nextWeek: return "Next week"
        }
    }

    public func date(from now: Date = Date(), calendar: Calendar = .current) -> Date {
        switch self {
        case .inOneHour:
            return calendar.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3_600)
        case .tomorrowMorning:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        case .nextWeek:
            let nextWeek = calendar.date(byAdding: .day, value: 7, to: now) ?? now.addingTimeInterval(604_800)
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: nextWeek) ?? nextWeek
        }
    }
}
