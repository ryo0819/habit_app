import SwiftData
import SwiftUI
import UserNotifications

/// 習慣アプリ。データは端末内の SwiftData だけに保存する。
/// 起動するとダッシュボード。左上のメニューから 習慣／記録／残り日数／設定 へ移る。
@main
struct HabitApp: App {
    private let container: ModelContainer
    private let notificationDelegate: NotificationDelegate
    @State private var router = AppRouter()

    init() {
        do {
            container = try ModelContainer(for: Habit.self, HabitLog.self, CountdownTarget.self)
        } catch {
            fatalError("データの置き場所を開けませんでした: \(error)")
        }
        notificationDelegate = NotificationDelegate(container: container)
        UNUserNotificationCenter.current().delegate = notificationDelegate
        NotificationScheduler.registerCategories()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(router)
                .tint(CountdownPalette.accent)
                .preferredColorScheme(.dark)
                .task {
                    _ = await NotificationScheduler.requestAuthorization()
                    NotificationScheduler.rescheduleAll(HabitStore(context: container.mainContext).activeHabits())
                }
        }
        .modelContainer(container)
    }
}
