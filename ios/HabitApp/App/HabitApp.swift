import SwiftData
import SwiftUI
import UserNotifications

/// 習慣アプリ。データは端末内の SwiftData だけに保存する。
/// タブ：今日（週の帯とタイムライン）／記録（月のカレンダー）／設定（書き出し・読み込み）
@main
struct HabitApp: App {
    private let container: ModelContainer
    private let notificationDelegate: NotificationDelegate

    init() {
        do {
            container = try ModelContainer(for: Habit.self, HabitLog.self)
        } catch {
            fatalError("データの置き場所を開けませんでした: \(error)")
        }
        notificationDelegate = NotificationDelegate(container: container)
        UNUserNotificationCenter.current().delegate = notificationDelegate
        NotificationScheduler.registerCategories()
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                TodayView()
                    .tabItem { Label("今日", systemImage: "list.bullet") }
                HistoryView()
                    .tabItem { Label("記録", systemImage: "calendar") }
                SettingsView()
                    .tabItem { Label("設定", systemImage: "gearshape") }
            }
            .tint(Color(red: 0.04, green: 0.48, blue: 0.49))
            .task {
                _ = await NotificationScheduler.requestAuthorization()
                NotificationScheduler.rescheduleAll(HabitStore(context: container.mainContext).activeHabits())
            }
        }
        .modelContainer(container)
    }
}
