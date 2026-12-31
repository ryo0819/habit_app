import Foundation
import SwiftData

/// 食事ページの記録の変更をまとめたもの。1 日 1 件などの決まりはここで守る。
@MainActor
struct MealStore {
    let context: ModelContext

    // MARK: 食べたもの

    /// まとめて記録する。今日の分なら、その日の目標も控える
    @discardableResult
    func add(_ drafts: [MealDraft], meal: MealKind, dayKey: String, todayKey: String, now: Date = .now) -> [MealEntry] {
        let added = drafts.enumerated().map { index, draft in
            // 並び順が選んだ順になるように、少しずつずらす
            let stamp = now.addingTimeInterval(Double(index) / 1000)
            return MealEntry(dayKey: dayKey, meal: meal, draft: draft, createdAt: stamp, updatedAt: stamp)
        }
        added.forEach { context.insert($0) }
        if dayKey == todayKey { keepTarget(on: todayKey) }
        save()
        return added
    }

    func update(entryID: String, draft: MealDraft, meal: MealKind) {
        let descriptor = FetchDescriptor<MealEntry>(predicate: #Predicate<MealEntry> { $0.id == entryID })
        guard let entry = try? context.fetch(descriptor).first else { return }
        entry.draft = draft
        entry.meal = meal
        entry.updatedAt = .now
        save()
    }

    func delete(entryIDs: [String]) {
        let descriptor = FetchDescriptor<MealEntry>(predicate: #Predicate<MealEntry> { entryIDs.contains($0.id) })
        for entry in (try? context.fetch(descriptor)) ?? [] { context.delete(entry) }
        save()
    }

    // MARK: 目標

    func profile() -> MealProfile? {
        let descriptor = FetchDescriptor<MealProfile>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        return try? context.fetch(descriptor).first
    }

    func saveProfile(_ values: MealProfileValues, todayKey: String, updatedAt: Date = .now) {
        if let current = profile() {
            current.values = values
            current.updatedAt = updatedAt
        } else {
            context.insert(MealProfile(values: values, updatedAt: updatedAt))
        }
        // 今日の控えがもうあるなら、新しい目標に合わせる
        if dayTarget(on: todayKey) != nil { keepTarget(on: todayKey) }
        save()
    }

    private func dayTarget(on dayKey: String) -> MealDayTarget? {
        let descriptor = FetchDescriptor<MealDayTarget>(predicate: #Predicate<MealDayTarget> { $0.dayKey == dayKey })
        return try? context.fetch(descriptor).first
    }

    private func keepTarget(on dayKey: String) {
        let target = MealTargetPlan(profile()?.values ?? .placeholder).target
        if let existing = dayTarget(on: dayKey) {
            existing.target = target
        } else {
            context.insert(MealDayTarget(dayKey: dayKey, target: target))
        }
    }

    // MARK: 体重

    /// 1 日 1 件。どちらも nil なら消す
    func saveBody(dayKey: String, weightKg: Double?, bodyFatPct: Double?) {
        let descriptor = FetchDescriptor<MealBodyRecord>(predicate: #Predicate<MealBodyRecord> { $0.dayKey == dayKey })
        let existing = (try? context.fetch(descriptor)) ?? []
        if weightKg == nil && bodyFatPct == nil {
            existing.forEach { context.delete($0) }
        } else if let record = existing.first {
            record.weightKg = weightKg
            record.bodyFatPct = bodyFatPct
            record.updatedAt = .now
        } else {
            context.insert(MealBodyRecord(dayKey: dayKey, weightKg: weightKg, bodyFatPct: bodyFatPct))
        }
        save()
    }

    // MARK: やること

    /// チェックを付け外しする。1 回だけの項目は、どの日に付けたかに関係なく外す
    func toggleCheck(_ item: MealTaskItem, on dayKey: String) {
        let id = item.id
        let descriptor = FetchDescriptor<MealTaskCheck>(predicate: #Predicate<MealTaskCheck> { $0.taskID == id })
        let checks = ((try? context.fetch(descriptor)) ?? []).filter { item.kind == .once || $0.dayKey == dayKey }
        if checks.isEmpty {
            context.insert(MealTaskCheck(taskID: id, dayKey: dayKey))
        } else {
            checks.forEach { context.delete($0) }
        }
        save()
    }

    func addTask(title: String, perWeek: Int) {
        context.insert(MealTask(title: title, perWeek: perWeek))
        save()
    }

    /// 一覧から外す。消さずに印を付けるので、元に戻せて、書き出しにも残る
    func hide(_ item: MealTaskItem) {
        let id = item.id
        let descriptor = FetchDescriptor<MealTask>(predicate: #Predicate<MealTask> { $0.id == id })
        if let task = try? context.fetch(descriptor).first {
            task.isHidden = true
            task.updatedAt = .now
        } else {
            context.insert(MealTask(id: id, title: "", perWeek: item.perWeek, isHidden: true))
        }
        save()
    }

    func restoreHiddenTasks() {
        let descriptor = FetchDescriptor<MealTask>(predicate: #Predicate<MealTask> { $0.isHidden })
        for task in (try? context.fetch(descriptor)) ?? [] {
            task.isHidden = false
            task.updatedAt = .now
        }
        save()
    }

    private func save() { try? context.save() }
}
