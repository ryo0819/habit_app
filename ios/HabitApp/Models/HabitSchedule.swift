import Foundation

/// 習慣の終わり方
enum HabitEndMode: Int, CaseIterable, Identifiable, Sendable {
    /// ずっと続ける
    case never = 0
    /// 決めた日まで（その日を含む）
    case onDay = 1
    /// 予定日を決めた回数こなしたら終わり
    case afterCount = 2

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .never: "終わらない"
        case .onDay: "日付まで"
        case .afterCount: "回数まで"
        }
    }
}

/// 習慣を「いつから・いつまで・どの曜日に」管理するか。
/// 日付は DayKey の文字列で比べる（"2026-12-30" の形なので、文字列の大小がそのまま日付の前後になる）。
/// 開始日より前と、最後の日より後は「管理対象外」で、達成率や連続日数に数えない。
struct HabitSchedule: Equatable, Sendable {
    enum End: Equatable, Sendable {
        case never
        /// この日まで（この日を含む）
        case onDay(String)
        /// 開始日から数えて、予定日（選んだ曜日）がこの回数になる日まで
        case afterCount(Int)
    }

    enum Status: Equatable, Sendable {
        /// 開始日がまだ来ていない
        case notStarted
        case active
        /// 最後の日が過ぎた
        case finished
    }

    /// Calendar の weekday（1 = 日曜 … 7 = 土曜）
    let weekdays: Set<Int>
    let startKey: String
    let end: End
    /// 最後の予定日になりうる日。終わらないなら nil。
    /// 回数で終わるときは、その回数目の予定日。
    let lastKey: String?

    init(weekdays: some Sequence<Int>, startKey: String, end: End, calendar: Calendar = .current) {
        let days = Set(weekdays).filter { (1...7).contains($0) }
        self.weekdays = days
        self.startKey = startKey
        self.end = end
        switch end {
        case .never:
            lastKey = nil
        case .onDay(let key):
            lastKey = key
        case .afterCount(let count):
            lastKey = Self.nthScheduledKey(count, weekdays: days, startKey: startKey, calendar: calendar)
        }
    }

    /// 開始日から最後の日までの間か（曜日は見ない）
    func isInRange(_ key: String) -> Bool {
        key >= startKey && (lastKey.map { key <= $0 } ?? true)
    }

    /// その日が管理する予定日か
    func isScheduled(on date: Date, calendar: Calendar = .current) -> Bool {
        isInRange(DayKey.make(date, calendar: calendar))
            && weekdays.contains(calendar.component(.weekday, from: date))
    }

    func status(asOf today: Date, calendar: Calendar = .current) -> Status {
        let key = DayKey.make(today, calendar: calendar)
        if key < startKey { return .notStarted }
        if let lastKey, key > lastKey { return .finished }
        return .active
    }

    /// from の日（その日を含む）以降の予定日を、早い順に最大 limit 件
    func occurrences(from date: Date, limit: Int, calendar: Calendar = .current) -> [Date] {
        guard limit > 0, !weekdays.isEmpty,
              let start = DayKey.date(from: startKey, calendar: calendar) else { return [] }
        var day = max(calendar.startOfDay(for: date), start)
        var result: [Date] = []
        // 曜日が1つでもあれば7日に1回は当たるので、limit 週ぶん見れば足りる
        for _ in 0..<(limit * 7 + 7) {
            let key = DayKey.make(day, calendar: calendar)
            if let lastKey, key > lastKey { break }
            if weekdays.contains(calendar.component(.weekday, from: day)) {
                result.append(day)
                if result.count == limit { break }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    /// fromKey から throughKey まで（両端を含む）の予定日の数。開始日・最後の日の外は数えない。
    func scheduledCount(fromKey: String, throughKey: String, calendar: Calendar = .current) -> Int {
        let lower = max(fromKey, startKey)
        let upper = lastKey.map { min(throughKey, $0) } ?? throughKey
        guard lower <= upper, !weekdays.isEmpty,
              let a = DayKey.date(from: lower, calendar: calendar),
              let b = DayKey.date(from: upper, calendar: calendar),
              let span = calendar.dateComponents([.day], from: a, to: b).day else { return 0 }
        let days = span + 1
        // どの7日間にも、選んだ曜日はちょうど weekdays.count 回ある
        var count = (days / 7) * weekdays.count
        guard let rest = calendar.date(byAdding: .day, value: (days / 7) * 7, to: a) else { return count }
        for offset in 0..<(days % 7) {
            if let d = calendar.date(byAdding: .day, value: offset, to: rest),
               weekdays.contains(calendar.component(.weekday, from: d)) {
                count += 1
            }
        }
        return count
    }

    /// 今日の時点での進み具合。doneKeys はこの習慣を完了した日の DayKey。
    func progress(doneKeys: Set<String>, today: Date, calendar: Calendar = .current) -> HabitProgress {
        let todayKey = DayKey.make(today, calendar: calendar)
        let status = self.status(asOf: today, calendar: calendar)

        let scheduledSoFar = scheduledCount(fromKey: startKey, throughKey: todayKey, calendar: calendar)
        let doneSoFar = doneKeys.filter { key in
            guard key <= todayKey, isInRange(key), let d = DayKey.date(from: key, calendar: calendar) else {
                return false
            }
            return weekdays.contains(calendar.component(.weekday, from: d))
        }.count

        var total: Int?
        if let lastKey {
            total = scheduledCount(fromKey: startKey, throughKey: lastKey, calendar: calendar)
        }

        // 連続：今日から予定日をさかのぼり、完了が続いている数。今日がまだなら今日は飛ばす（途切れにしない）。
        var streak = 0
        var day = calendar.startOfDay(for: today)
        if let lastKey, todayKey > lastKey, let last = DayKey.date(from: lastKey, calendar: calendar) {
            day = last
        }
        var isFirst = true
        while true {
            let key = DayKey.make(day, calendar: calendar)
            if key < startKey { break }
            if weekdays.contains(calendar.component(.weekday, from: day)) {
                if doneKeys.contains(key) {
                    streak += 1
                } else if !(isFirst && key == todayKey) {
                    break
                }
            }
            isFirst = false
            guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
            if weekdays.isEmpty { break }
        }

        return HabitProgress(status: status, scheduledSoFar: scheduledSoFar, doneSoFar: doneSoFar,
                             streak: streak, total: total,
                             remaining: total.map { max(0, $0 - scheduledSoFar) })
    }

    /// 開始日から数えて count 回目の予定日
    private static func nthScheduledKey(_ count: Int, weekdays: Set<Int>, startKey: String,
                                        calendar: Calendar) -> String? {
        guard count > 0, !weekdays.isEmpty,
              var day = DayKey.date(from: startKey, calendar: calendar) else { return nil }
        var remaining = count
        // 7日ごとに weekdays.count 回ずつ当たるので、丸ごとの週は飛ばす
        if remaining > weekdays.count {
            let weeks = (remaining - 1) / weekdays.count
            guard let jumped = calendar.date(byAdding: .day, value: weeks * 7, to: day) else { return nil }
            day = jumped
            remaining -= weeks * weekdays.count
        }
        for _ in 0..<7 {
            if weekdays.contains(calendar.component(.weekday, from: day)) {
                remaining -= 1
                if remaining == 0 { return DayKey.make(day, calendar: calendar) }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
        }
        return nil
    }
}

/// 1つの習慣の、今日の時点での進み具合
struct HabitProgress: Equatable, Sendable {
    let status: HabitSchedule.Status
    /// 開始日から今日まで（終わっていれば最後の日まで）の予定日の数
    let scheduledSoFar: Int
    /// そのうち完了した日の数
    let doneSoFar: Int
    /// 予定日の連続完了数（今日がまだなら昨日までで数える）
    let streak: Int
    /// 予定日の全体の数（終わりがあるときだけ）
    let total: Int?
    /// 今日より後に残っている予定日の数（終わりがあるときだけ）
    let remaining: Int?

    /// 達成率（0〜1）。まだ予定日が来ていなければ nil。
    var rate: Double? {
        scheduledSoFar == 0 ? nil : Double(doneSoFar) / Double(scheduledSoFar)
    }
}
