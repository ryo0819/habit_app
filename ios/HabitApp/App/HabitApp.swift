import SwiftData
import SwiftUI
import UserNotifications

/// 習慣アプリ。データは端末内の SwiftData だけに保存する。
/// 起動するとダッシュボード。左上のメニューから 習慣／記録／食事／残り日数／設定 へ移る。
@main
struct HabitApp: App {
    private let container: ModelContainer
    private let notificationDelegate: NotificationDelegate
    @State private var router = AppRouter()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        do {
            container = try ModelContainer(
                for: Habit.self, HabitLog.self, CountdownTarget.self,
                MealEntry.self, MealProfile.self, MealBodyRecord.self,
                MealTaskCheck.self, MealTask.self, MealDayTarget.self
            )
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
                    // 期間の設定を足す前に作った習慣に、開始日（作成日）を入れておく
                    HabitStore(context: container.mainContext).fillMissingStartDays()
                    _ = await NotificationScheduler.requestAuthorization()
                    NotificationScheduler.rescheduleAll(HabitStore(context: container.mainContext).activeHabits())
                }
                // アプリに戻るたびに予約し直す。開始日を迎えた・終わりが近い・終わった習慣の通知を切り替えるため。
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    NotificationScheduler.rescheduleAll(HabitStore(context: container.mainContext).activeHabits())
                }
        }
        .modelContainer(container)
    }
}
