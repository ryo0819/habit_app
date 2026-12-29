import Foundation
import UserNotifications

/// ローカル通知の予約。
/// 習慣ごとに「毎日（または指定曜日）この時刻」のくり返し通知を1件ずつ予約する。
/// 完了したかどうかでは止めも消しもしないので、前の日の状態に左右されず毎日鳴る。
/// iPhone の予約上限は1アプリ64件。毎日なら1習慣1件、曜日指定なら曜日の数だけ使う。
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

    static func schedule(_ habit: Habit) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers(for: habit.id))
        guard !habit.isArchived else { return }

        let content = UNMutableNotificationContent()
        content.title = habit.name
        content.body = "\(habit.timeText) の習慣の時間です"
        content.sound = .default
        content.categoryIdentifier = categoryID
        content.userInfo = [habitIDKey: habit.id.uuidString]

        func add(_ id: String, _ components: DateComponents) {
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in }
        }

        var components = DateComponents()
        components.hour = habit.reminderHour
        components.minute = habit.reminderMinute
        if habit.isEveryDay {
            add("\(habit.id.uuidString).daily", components)
        } else {
            for weekday in Set(habit.weekdays).sorted() {
                components.weekday = weekday
                add("\(habit.id.uuidString).wd\(weekday)", components)
            }
        }
    }

    static func cancel(habitID: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: identifiers(for: habitID))
    }

    /// 起動時に全件を予約し直す（OSの更新などで消えていても直る）
    static func rescheduleAll(_ habits: [Habit]) {
        habits.forEach(schedule)
    }

    /// 読み込みで全部置き換えたときなど、予約を一度全部消してから入れ直す
    static func replaceAll(_ habits: [Habit]) {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        habits.forEach(schedule)
    }

    static func identifiers(for id: UUID) -> [String] {
        ["\(id.uuidString).daily"] + (1...7).map { "\(id.uuidString).wd\($0)" }
    }
}
