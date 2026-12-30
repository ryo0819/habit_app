import Foundation

/// 「端末のカレンダーでの1日」を表す文字列キー（例 "2026-12-29"）を作る。
enum DayKey {
    static func make(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// キーをその日の 0:00 の Date に戻す
    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// date から days 日ずらした日。today より先へは進まない。
    static func shift(_ date: Date, by days: Int, upTo today: Date = .now, calendar: Calendar = .current) -> Date {
        let moved = calendar.date(byAdding: .day, value: days, to: date) ?? date
        return min(moved, calendar.startOfDay(for: today))
    }

    static func startOfMonth(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    /// その月の日付（0:00）の一覧
    static func days(inMonthOf date: Date, calendar: Calendar = .current) -> [Date] {
        let start = startOfMonth(date, calendar: calendar)
        guard let range = calendar.range(of: .day, in: .month, for: start) else { return [] }
        return range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
    }

    /// date を含む週（日曜はじまり）の7日
    static func week(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let day = calendar.startOfDay(for: date)
        let offset = calendar.component(.weekday, from: day) - 1
        guard let start = calendar.date(byAdding: .day, value: -offset, to: day) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}
