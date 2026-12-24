import Foundation

public struct Reminder: Codable, Equatable, Identifiable {
    public let id: UUID
    public var title: String
    public var note: String
    public var dueAt: Date
    public var isCompleted: Bool
    public var repeatsUntilCompleted: Bool
    public var repeatInterval: ReminderRepeatInterval
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        note: String = "",
        dueAt: Date,
        isCompleted: Bool = false,
        repeatsUntilCompleted: Bool = true,
        repeatInterval: ReminderRepeatInterval = .fifteenMinutes,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = note
        self.dueAt = dueAt
        self.isCompleted = isCompleted
        self.repeatsUntilCompleted = repeatsUntilCompleted
        self.repeatInterval = repeatInterval
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case note
        case dueAt
        case isCompleted
        case repeatsUntilCompleted
        case repeatInterval
        case createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        note = try container.decode(String.self, forKey: .note)
        dueAt = try container.decode(Date.self, forKey: .dueAt)
        isCompleted = try container.decode(Bool.self, forKey: .isCompleted)
        repeatsUntilCompleted = try container.decodeIfPresent(
            Bool.self,
            forKey: .repeatsUntilCompleted
        ) ?? true
        repeatInterval = try container.decodeIfPresent(
            ReminderRepeatInterval.self,
            forKey: .repeatInterval
        ) ?? .fifteenMinutes
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
}

public enum ReminderRepeatInterval: Int, CaseIterable, Codable, Identifiable {
    case fiveMinutes = 5
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case oneHour = 60

    public var id: Self { self }

    public var title: String {
        self == .oneHour ? "1 hour" : "\(rawValue) minutes"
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
