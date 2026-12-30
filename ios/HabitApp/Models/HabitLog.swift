import Foundation
import SwiftData

/// 「この習慣を、この日に完了した」という1件の記録。
/// 日付ごとに独立した行なので、ある日の記録を付け外ししても他の日には影響しない。
/// 未完了の日は行が無いだけで、何も持ち越さない。
@Model
final class HabitLog {
    /// 端末のカレンダーでの日付（例 "2026-12-29"）。DayKey で作る。
    /// Date で持つと旅行などでタイムゾーンが変わったときに日付がずれるため、文字列にしている。
    var dayKey: String = ""
    var completedAt: Date = Date()
    var habit: Habit?

    init(habit: Habit, dayKey: String, completedAt: Date = .now) {
        self.habit = habit
        self.dayKey = dayKey
        self.completedAt = completedAt
    }
}

extension Sequence where Element == HabitLog {
    /// 習慣ごとの「完了した日の DayKey」の集合
    func doneDayKeys() -> [UUID: Set<String>] {
        var result: [UUID: Set<String>] = [:]
        for log in self {
            guard let id = log.habit?.id else { continue }
            result[id, default: []].insert(log.dayKey)
        }
        return result
    }
}
