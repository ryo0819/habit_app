import Foundation
import SwiftData

/// 完了記録の付け外しをまとめたもの。画面と通知のどちらから付けても同じ処理を通す。
@MainActor
struct HabitStore {
    let context: ModelContext

    func log(for habit: Habit, on dayKey: String) -> HabitLog? {
        habit.logs?.first { $0.dayKey == dayKey }
    }

    /// 完了・未完了を切り替える。その日の記録だけを触り、他の日は変えない。戻り値は切り替えた後の状態。
    @discardableResult
    func toggle(_ habit: Habit, on dayKey: String) -> Bool {
        if let existing = log(for: habit, on: dayKey) {
            context.delete(existing)
            try? context.save()
            return false
        }
        context.insert(HabitLog(habit: habit, dayKey: dayKey))
        try? context.save()
        return true
    }

    /// 未完了なら完了にする（通知の「完了にする」用）。新しく付けたら true。
    @discardableResult
    func complete(_ habit: Habit, on dayKey: String) -> Bool {
        guard log(for: habit, on: dayKey) == nil else { return false }
        return toggle(habit, on: dayKey)
    }

    func habit(withID id: UUID) -> Habit? {
        var descriptor = FetchDescriptor<Habit>(predicate: #Predicate<Habit> { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func activeHabits() -> [Habit] {
        let descriptor = FetchDescriptor<Habit>(predicate: #Predicate<Habit> { !$0.isArchived })
        return ((try? context.fetch(descriptor)) ?? []).sorted { $0.minutesOfDay < $1.minutesOfDay }
    }
}
