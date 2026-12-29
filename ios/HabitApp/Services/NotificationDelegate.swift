import Foundation
import SwiftData
import UserNotifications

/// 通知の「完了にする」ボタンを受け取る。
/// 記録する日は「ボタンを押した日」ではなく「通知が届いた日」。
/// 翌朝に前日の通知から押しても、前日の記録になる。
@MainActor
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    /// アプリを開いているときもバナーを出す
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == NotificationScheduler.completeActionID,
              let idString = response.notification.request.content
                .userInfo[NotificationScheduler.habitIDKey] as? String,
              let id = UUID(uuidString: idString) else { return }
        let dayKey = DayKey.make(response.notification.date)
        await MainActor.run {
            let store = HabitStore(context: container.mainContext)
            if let habit = store.habit(withID: id) {
                store.complete(habit, on: dayKey)
            }
        }
    }
}
