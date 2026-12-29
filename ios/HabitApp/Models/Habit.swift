import Foundation
import SwiftData

/// 習慣そのもの。
/// 全プロパティに既定値を持たせ、unique 制約は付けていない（あとで iCloud 同期を足すときにそのまま使えるように）。
@Model
final class Habit {
    var id: UUID = UUID()
    var name: String = ""
    /// 通知する時刻（端末のタイムゾーンでの時・分）
    var reminderHour: Int = 7
    var reminderMinute: Int = 0
    /// 通知する曜日。Calendar の weekday（1 = 日曜 … 7 = 土曜）。7つ全部なら毎日。
    var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
    var logs: [HabitLog]? = []

    init(id: UUID = UUID(), name: String, hour: Int, minute: Int,
         weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7], sortOrder: Int = 0, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.reminderHour = hour
        self.reminderMinute = minute
        self.weekdays = weekdays
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    var isEveryDay: Bool { Set(weekdays).count == 7 }
    var timeText: String { String(format: "%02d:%02d", reminderHour, reminderMinute) }
    var minutesOfDay: Int { reminderHour * 60 + reminderMinute }

    func isScheduled(on date: Date, calendar: Calendar = .current) -> Bool {
        weekdays.contains(calendar.component(.weekday, from: date))
    }

    func isDone(on dayKey: String) -> Bool {
        logs?.contains { $0.dayKey == dayKey } ?? false
    }
}
