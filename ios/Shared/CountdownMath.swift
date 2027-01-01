import Foundation

/// 1年のうち、どれだけ過ぎてどれだけ残っているか。
/// 「残り」には今日を含めない（12月31日は今年の残り0日）。
struct YearProgress: Equatable {
    let year: Int
    /// その年の日数（365 か 366）
    let length: Int
    /// 今日より前に過ぎた日数（1月1日は0）
    let passed: Int

    var left: Int { length - 1 - passed }
    var fraction: Double { Double(passed) / Double(length) }
    var percentText: String { "\(Int((fraction * 100).rounded()))%" }
}

/// 秒まで出す残り時間
struct TimeLeft: Equatable {
    let days: Int
    let hours: Int
    let minutes: Int
    let seconds: Int

    /// 「13時間05分09秒」
    var clockText: String { String(format: "%d時間%02d分%02d秒", hours, minutes, seconds) }
    /// 「74日 13時間05分09秒」。1日を切ったら時間から。
    var text: String { days > 0 ? "\(days)日 \(clockText)" : clockText }
}

/// 残り日数の計算。アプリとウィジェットの両方で使う。
enum CountdownMath {
    static func year(of date: Date, calendar: Calendar = .current) -> YearProgress {
        let year = calendar.component(.year, from: date)
        let length = calendar.range(of: .day, in: .year, for: date)?.count ?? 365
        let passed = (calendar.ordinality(of: .day, in: .year, for: date) ?? 1) - 1
        return YearProgress(year: year, length: length, passed: passed)
    }

    /// 今週（日曜はじまり、土曜まで）の残り日数。今日は含めない。
    static func weekLeft(_ date: Date, calendar: Calendar = .current) -> Int {
        7 - calendar.component(.weekday, from: date)
    }

    /// 今月の残り日数。今日は含めない。
    static func monthLeft(_ date: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.range(of: .day, in: .month, for: date)?.count ?? 30
        return days - calendar.component(.day, from: date)
    }

    /// date から target までの日数（日付だけで数える）。明日なら1、今日なら0、過ぎていれば負。
    static func days(from date: Date, to target: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                to: calendar.startOfDay(for: target)).day ?? 0
    }

    /// now から end までの残り時間。end を過ぎていれば nil。
    static func timeLeft(from now: Date, to end: Date, calendar: Calendar = .current) -> TimeLeft? {
        guard now < end else { return nil }
        let c = calendar.dateComponents([.day, .hour, .minute, .second], from: now, to: end)
        return TimeLeft(days: c.day ?? 0, hours: c.hour ?? 0, minutes: c.minute ?? 0, seconds: c.second ?? 0)
    }

    /// 今年が終わるまでの残り時間。日数は YearProgress.left（今日を含めない残り日数）と同じになる。
    static func yearTimeLeft(from now: Date, calendar: Calendar = .current) -> TimeLeft? {
        calendar.dateInterval(of: .year, for: now).flatMap { timeLeft(from: now, to: $0.end, calendar: calendar) }
    }

    /// 「75日」「今日」「終了」
    static func label(daysLeft: Int) -> String {
        if daysLeft > 0 { return "\(daysLeft)日" }
        return daysLeft == 0 ? "今日" : "終了"
    }

    /// date のあとに来る深夜0時を count 個（ウィジェットの更新時刻）
    static func nextMidnights(after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        let start = calendar.startOfDay(for: date)
        return (1...max(count, 1)).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}
