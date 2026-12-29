import Foundation
import SwiftData

/// 残り日数ページの「目標の日」。日付は DayKey の文字列で持つ（タイムゾーンが変わってもずれないように）。
@Model
final class CountdownTarget {
    var id: UUID = UUID()
    var title: String = ""
    /// 例 "2027-03-14"
    var dayKey: String = ""
    var createdAt: Date = Date()

    init(title: String, dayKey: String, createdAt: Date = .now) {
        self.title = title
        self.dayKey = dayKey
        self.createdAt = createdAt
    }

    var date: Date? { DayKey.date(from: dayKey) }
}
