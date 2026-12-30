import Foundation
import UserNotifications

/// ローカル通知の予約。
/// 習慣ごとに「毎日（または指定曜日）この時刻」のくり返し通知を1件ずつ予約する。
/// 完了したかどうかでは止めも消しもしないので、前の日の状態に左右されず毎日鳴る。
/// iPhone の予約上限は1アプリ64件。毎日なら1習慣1件、曜日指定なら曜日の数だけ使う。
/// 開始日がまだ先か終わりが近い習慣は、1回ずつの通知を最大7件使う（plan を参照）。
enum NotificationScheduler {
    static let categoryID = "HABIT_REMINDER"
    static let completeActionID = "COMPLETE_HABIT"
    static let habitIDKey = "habitID"

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// 通知に「完了にする」ボタンを付ける
    static func registerCategories() {
        let complete = UNNotificationAction(identifier: completeActionID, title: "完了にする", options: [])
        let category = UNNotificationCategory(identifier: categoryID, actions: [complete],
                                              intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// 期間があるときに、1回ずつの通知として予約する上限（1習慣あたり）
    static let onceLimit = 7

    static func schedule(_ habit: Habit, now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers(for: habit.id))
        let decided = plan(schedule: habit.schedule(), hour: habit.reminderHour, minute: habit.reminderMinute,
                           isArchived: habit.isArchived, now: now)
        if case .none = decided { return }

        let content = UNMutableNotificationContent()
        content.title = habit.name
        content.body = "\(habit.timeText) の習慣の時間です"
        content.sound = .default
        content.categoryIdentifier = categoryID
        content.userInfo = [habitIDKey: habit.id.uuidString]

        func add(_ id: String, _ components: DateComponents, repeats: Bool) {
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in }
        }

        switch decided {
        case .none:
            return
        case .repeating(let weekdays):
            var components = DateComponents()
            components.hour = habit.reminderHour
            components.minute = habit.reminderMinute
            if let weekdays {
                for weekday in weekdays {
                    components.weekday = weekday
                    add("\(habit.id.uuidString).wd\(weekday)", components, repeats: true)
                }
            } else {
                add("\(habit.id.uuidString).daily", components, repeats: true)
            }
        case .once(let list):
            for (index, components) in list.enumerated() {
                add("\(habit.id.uuidString).once\(index)", components, repeats: false)
            }
        }
    }

    /// どう予約するかを決める（画面や通知センターに触らないので、テストで確かめられる）。
    /// - 開始日が来ていて、終わりが無いか、終わりまでに予定日が onceLimit 回より多く残っている：
    ///   これまでどおり、くり返しの通知（毎日か、曜日ごと）
    /// - 開始日がまだ先、または終わりが近い：これからの予定日を1回ずつ、最大 onceLimit 件
    ///   （くり返しの通知には始まりと終わりを付けられないため）
    /// - 終わった、またはアーカイブ：予約しない
    /// 起動したときとアプリに戻ったときに予約し直すので、終わりが近づくと自動で1回ずつに切り替わる。
    static func plan(schedule: HabitSchedule, hour: Int, minute: Int, isArchived: Bool,
                     now: Date, calendar: Calendar = .current) -> NotificationPlan {
        guard !isArchived, !schedule.weekdays.isEmpty else { return .none }
        // 今日の分は時刻が過ぎていれば外れるので、2件多く見ておく
        let upcoming = schedule.occurrences(from: now, limit: onceLimit + 2, calendar: calendar)
            .compactMap { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: $0) }
            .filter { $0 > now }
        guard !upcoming.isEmpty else { return .none }

        let started = schedule.startKey <= DayKey.make(now, calendar: calendar)
        if started && (schedule.lastKey == nil || upcoming.count > onceLimit) {
            return .repeating(weekdays: schedule.weekdays.count == 7 ? nil : schedule.weekdays.sorted())
        }
        return .once(upcoming.prefix(onceLimit).map { date in
            var c = calendar.dateComponents([.year, .month, .day], from: date)
            c.hour = hour
            c.minute = minute
            return c
        })
    }

    static func cancel(habitID: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: identifiers(for: habitID))
    }

    /// 起動時に全件を予約し直す（OSの更新などで消えていても直る）
    static func rescheduleAll(_ habits: [Habit]) {
        habits.forEach { schedule($0) }
    }

    /// 読み込みで全部置き換えたときなど、予約を一度全部消してから入れ直す
    static func replaceAll(_ habits: [Habit]) {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        habits.forEach { schedule($0) }
    }

    static func identifiers(for id: UUID) -> [String] {
        ["\(id.uuidString).daily"] + (1...7).map { "\(id.uuidString).wd\($0)" }
            + (0..<onceLimit).map { "\(id.uuidString).once\($0)" }
    }
}

/// 1つの習慣の通知の予約のしかた
enum NotificationPlan: Equatable, Sendable {
    case none
    /// くり返しの通知。weekdays が nil なら毎日。
    case repeating(weekdays: [Int]?)
    /// 1回ずつの通知（年・月・日・時・分）
    case once([DateComponents])
}
