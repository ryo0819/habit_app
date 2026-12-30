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

    // 期間の設定（あとから足した項目）。既存のデータを引き継げるように、どれも nil を許す。
    /// 管理を始める日（DayKey）。nil は「まだ決めていない」で、起動時に作成日から埋める。
    var startDayKey: String?
    /// 終わり方。HabitEndMode の rawValue（nil は終わらない）
    var endModeRaw: Int?
    /// 「日付まで」のときの最後の日（DayKey）
    var endDayKey: String?
    /// 「回数まで」のときの回数（予定日の数）
    var endCount: Int?

    @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
    var logs: [HabitLog]? = []

    init(id: UUID = UUID(), name: String, hour: Int, minute: Int,
         weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7], sortOrder: Int = 0, createdAt: Date = .now,
         startDayKey: String? = nil) {
        self.id = id
        self.name = name
        self.reminderHour = hour
        self.reminderMinute = minute
        self.weekdays = weekdays
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.startDayKey = startDayKey
    }

    var isEveryDay: Bool { Set(weekdays).count == 7 }
    var timeText: String { String(format: "%02d:%02d", reminderHour, reminderMinute) }
    var minutesOfDay: Int { reminderHour * 60 + reminderMinute }

    var endMode: HabitEndMode {
        get { HabitEndMode(rawValue: endModeRaw ?? 0) ?? .never }
        set { endModeRaw = newValue.rawValue }
    }

    /// 開始日。決めていなければ作成日、それより前に記録があればいちばん古い記録の日。
    var effectiveStartKey: String {
        if let startDayKey, DayKey.date(from: startDayKey) != nil { return startDayKey }
        let created = DayKey.make(createdAt)
        guard let earliest = logs?.map(\.dayKey).filter({ DayKey.date(from: $0) != nil }).min() else {
            return created
        }
        return min(created, earliest)
    }

    var scheduleEnd: HabitSchedule.End {
        switch endMode {
        case .never:
            return .never
        case .onDay:
            guard let endDayKey, DayKey.date(from: endDayKey) != nil else { return .never }
            return .onDay(endDayKey)
        case .afterCount:
            guard let endCount, endCount > 0 else { return .never }
            return .afterCount(endCount)
        }
    }

    func schedule(calendar: Calendar = .current) -> HabitSchedule {
        HabitSchedule(weekdays: weekdays, startKey: effectiveStartKey, end: scheduleEnd, calendar: calendar)
    }

    /// その日が管理する予定日か（曜日が合い、開始日から最後の日までの間）
    func isScheduled(on date: Date, calendar: Calendar = .current) -> Bool {
        schedule(calendar: calendar).isScheduled(on: date, calendar: calendar)
    }

    func isDone(on dayKey: String) -> Bool {
        logs?.contains { $0.dayKey == dayKey } ?? false
    }
}
