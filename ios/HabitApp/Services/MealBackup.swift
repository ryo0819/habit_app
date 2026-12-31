import Foundation
import SwiftData

/// 食事ページの書き出しファイル。Web 版（src/meal/backup.ts）と同じ形で、どちらで書き出しても、もう一方で読める。
///
/// ```json
/// { "format": "meal-backup", "version": 1, "exportedAt": "2026-12-31T03:00:00.000Z",
///   "profile": { "sex": "male", "age": 35, "heightCm": 170, "weightKg": 70, "bodyFatPct": null, "activity": 1.65,
///                "goalRate": -0.15, "proteinPerKg": 2, "adjustKcal": 0, "avoid": ["卵"], "updatedAt": "…" },
///   "entries": [{ "id": "…", "day": "2026-12-31", "meal": "lunch", "name": "鮭おにぎり", "serving": "1個",
///                 "quantity": 2, "protein": 4.5, "fat": 1.2, "carb": 38, "kcal": 181,
///                 "createdAt": "…", "updatedAt": "…" }],
///   "body": [{ "day": "2026-12-31", "weightKg": 70.2, "bodyFatPct": null, "updatedAt": "…" }],
///   "checks": [{ "taskId": "steps", "day": "2026-12-31" }],
///   "tasks": [{ "id": "…", "title": "水を2L飲む", "perWeek": 0, "hidden": false, "updatedAt": "…" }],
///   "dayTargets": [{ "day": "2026-12-31", "protein": 140, "fat": 60, "carb": 265, "kcal": 2160 }] }
/// ```
/// 形を変えるときは version を上げ、古い版も読めるようにする。習慣の書き出し（habit-backup）とは別のファイル。
struct MealBackupFile: Codable, Equatable {
    static let formatName = "meal-backup"
    static let currentVersion = 1

    var format: String = formatName
    var version: Int = currentVersion
    var exportedAt: Date
    var profile: ProfileRecord?
    var entries: [EntryRecord] = []
    var body: [BodyRecord] = []
    var checks: [CheckRecord] = []
    var tasks: [TaskRecord] = []
    var dayTargets: [DayTargetRecord] = []

    struct ProfileRecord: Codable, Equatable {
        var sex: String
        var age: Double
        var heightCm: Double
        var weightKg: Double
        var bodyFatPct: Double?
        var activity: Double
        var goalRate: Double
        var proteinPerKg: Double
        var adjustKcal: Double?
        var avoid: [String]?
        var updatedAt: Date?
    }

    struct EntryRecord: Codable, Equatable {
        var id: String
        var day: String
        var meal: String
        var name: String
        var serving: String?
        var quantity: Double
        var protein: Double
        var fat: Double
        var carb: Double
        var kcal: Double
        var createdAt: Date?
        var updatedAt: Date?
    }

    struct BodyRecord: Codable, Equatable {
        var day: String
        var weightKg: Double?
        var bodyFatPct: Double?
        var updatedAt: Date?
    }

    struct CheckRecord: Codable, Hashable {
        var taskId: String
        var day: String
    }

    struct TaskRecord: Codable, Equatable {
        var id: String
        var title: String?
        var perWeek: Int?
        var hidden: Bool?
        var updatedAt: Date?
    }

    struct DayTargetRecord: Codable, Equatable {
        var day: String
        var protein: Double
        var fat: Double
        var carb: Double
        var kcal: Double
    }
}

/// 読み込む前に見せる中身の要約
struct MealBackupPreview {
    let file: MealBackupFile
    /// 形がおかしくて取り込まない行の数
    let skippedCount: Int
}

enum MealBackupError: LocalizedError {
    case unreadable
    case notBackup
    case unsupportedVersion

    var errorDescription: String? {
        switch self {
        case .unreadable: "ファイルを読めませんでした。書き出したJSONファイルを選んでください。"
        case .notBackup: "食事の書き出しファイルではないようです。"
        case .unsupportedVersion: "新しい版のファイルです。アプリを更新してください。"
        }
    }
}

@MainActor
enum MealBackupService {
    // MARK: 書き出し

    static func makeFile(context: ModelContext, now: Date = .now) throws -> MealBackupFile {
        let entries = try context.fetch(FetchDescriptor<MealEntry>(sortBy: [SortDescriptor(\.createdAt)]))
        let body = try context.fetch(FetchDescriptor<MealBodyRecord>(sortBy: [SortDescriptor(\.dayKey)]))
        let checks = try context.fetch(FetchDescriptor<MealTaskCheck>(sortBy: [SortDescriptor(\.dayKey)]))
        let tasks = try context.fetch(FetchDescriptor<MealTask>(sortBy: [SortDescriptor(\.updatedAt)]))
        let targets = try context.fetch(FetchDescriptor<MealDayTarget>(sortBy: [SortDescriptor(\.dayKey)]))
        var file = MealBackupFile(exportedAt: now)
        file.profile = MealStore(context: context).profile().map { profileRecord($0) }
        file.entries = entries.map { entryRecord($0) }
        file.body = body.map {
            .init(day: $0.dayKey, weightKg: $0.weightKg, bodyFatPct: $0.bodyFatPct, updatedAt: $0.updatedAt)
        }
        file.checks = checks.map { .init(taskId: $0.taskID, day: $0.dayKey) }
        file.tasks = tasks.map {
            .init(id: $0.id, title: $0.title, perWeek: $0.perWeek, hidden: $0.isHidden, updatedAt: $0.updatedAt)
        }
        file.dayTargets = targets.map {
            .init(day: $0.dayKey, protein: $0.protein, fat: $0.fat, carb: $0.carb, kcal: $0.kcal)
        }
        return file
    }

    private static func profileRecord(_ profile: MealProfile) -> MealBackupFile.ProfileRecord {
        let v = profile.values
        return .init(sex: v.sex.rawValue, age: v.age, heightCm: v.heightCm, weightKg: v.weightKg,
                     bodyFatPct: v.bodyFatPct, activity: v.activity, goalRate: v.goalRate,
                     proteinPerKg: v.proteinPerKg, adjustKcal: v.adjustKcal, avoid: v.avoid,
                     updatedAt: profile.updatedAt)
    }

    private static func entryRecord(_ e: MealEntry) -> MealBackupFile.EntryRecord {
        .init(id: e.id, day: e.dayKey, meal: e.mealRaw, name: e.name, serving: e.serving, quantity: e.quantity,
              protein: e.protein, fat: e.fat, carb: e.carb, kcal: e.kcal,
              createdAt: e.createdAt, updatedAt: e.updatedAt)
    }

    nonisolated static func encode(_ file: MealBackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(isoFormatter(fractional: true).string(from: date))
        }
        return try encoder.encode(file)
    }

    // MARK: 読み込み

    /// 中身を読み、使える行だけを残す
    nonisolated static func read(_ data: Data) throws -> MealBackupPreview {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = isoFormatter(fractional: true).date(from: text)
                ?? isoFormatter(fractional: false).date(from: text) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "日時の形が違います: \(text)")
        }
        // まず format と version だけ見て、別のファイルや新しすぎる版をはじく
        struct Header: Decodable { var format: String?; var version: Int? }
        guard let header = try? decoder.decode(Header.self, from: data) else { throw MealBackupError.unreadable }
        guard header.format == MealBackupFile.formatName else { throw MealBackupError.notBackup }
        guard let version = header.version, version <= MealBackupFile.currentVersion else {
            throw MealBackupError.unsupportedVersion
        }
        guard let raw = try? decoder.decode(RawFile.self, from: data) else { throw MealBackupError.unreadable }
        return raw.cleaned()
    }

    /// 1 行の形が違っても、ほかの行は読めるようにする
    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?

        init(from decoder: Decoder) throws {
            value = try? decoder.singleValueContainer().decode(Value.self)
        }
    }

    private struct RawFile: Decodable {
        var exportedAt: Lossy<Date>?
        var profile: Lossy<MealBackupFile.ProfileRecord>?
        var entries: [Lossy<MealBackupFile.EntryRecord>]?
        var body: [Lossy<MealBackupFile.BodyRecord>]?
        var checks: [Lossy<MealBackupFile.CheckRecord>]?
        var tasks: [Lossy<MealBackupFile.TaskRecord>]?
        var dayTargets: [Lossy<MealBackupFile.DayTargetRecord>]?

        func cleaned() -> MealBackupPreview {
            var file = MealBackupFile(exportedAt: exportedAt?.value ?? .now)
            var skipped = 0

            func rows<Row>(_ list: [Lossy<Row>]?, key: (Row) -> String, isValid: (Row) -> Bool) -> [Row] {
                var seen = Set<String>()
                let all = list ?? []
                let kept = all.compactMap(\.value).filter { isValid($0) && seen.insert(key($0)).inserted }
                skipped += all.count - kept.count
                return kept
            }

            file.profile = profile?.value.flatMap { MealBackupService.values(from: $0) == nil ? nil : $0 }
            if profile != nil && file.profile == nil { skipped += 1 }
            file.entries = rows(entries, key: \.id, isValid: MealBackupService.isValid)
            file.body = rows(body, key: \.day, isValid: MealBackupService.isValid)
            file.checks = rows(checks, key: { "\($0.taskId)|\($0.day)" }, isValid: {
                !$0.taskId.isEmpty && MealBackupService.isDay($0.day)
            })
            file.tasks = rows(tasks, key: \.id, isValid: MealBackupService.isValid)
            file.dayTargets = rows(dayTargets, key: \.day, isValid: {
                MealBackupService.isDay($0.day) && $0.kcal > 0
                    && MealBackupService.isMacros($0.protein, $0.fat, $0.carb, $0.kcal)
            })
            return MealBackupPreview(file: file, skippedCount: skipped)
        }
    }

    /// 取り込む。戻り値は、足したか新しくした件数
    /// - merge：同じ記録は更新日時が新しい方を残す。チェックと目標の控えは、今ないものだけ足す
    /// - replace：食事ページの今のデータを消して、ファイルの中身にする（習慣などは変えない）
    @discardableResult
    static func apply(_ preview: MealBackupPreview, mode: ImportMode, context: ModelContext) throws -> Int {
        if mode == .replace { try deleteAll(context: context) }
        let file = preview.file
        var changed = 0
        changed += try applyProfile(file.profile, context: context)
        changed += try applyEntries(file.entries, context: context)
        changed += try applyBody(file.body, context: context)
        changed += try applyTasks(file.tasks, context: context)
        changed += try applyChecks(file.checks, context: context)
        changed += try applyDayTargets(file.dayTargets, context: context)
        try context.save()
        return changed
    }

    private static func deleteAll(context: ModelContext) throws {
        try context.delete(model: MealEntry.self)
        try context.delete(model: MealProfile.self)
        try context.delete(model: MealBodyRecord.self)
        try context.delete(model: MealTaskCheck.self)
        try context.delete(model: MealTask.self)
        try context.delete(model: MealDayTarget.self)
        try context.save()
    }

    private static func applyProfile(_ record: MealBackupFile.ProfileRecord?, context: ModelContext) throws -> Int {
        guard let record, let values = Self.values(from: record) else { return 0 }
        let updatedAt = record.updatedAt ?? .distantPast
        if let current = MealStore(context: context).profile() {
            guard updatedAt > current.updatedAt else { return 0 }
            current.values = values
            current.updatedAt = updatedAt
        } else {
            context.insert(MealProfile(values: values, updatedAt: updatedAt))
        }
        return 1
    }

    private static func applyEntries(_ records: [MealBackupFile.EntryRecord], context: ModelContext) throws -> Int {
        var byID: [String: MealEntry] = [:]
        for entry in try context.fetch(FetchDescriptor<MealEntry>()) { byID[entry.id] = entry }
        var changed = 0
        for record in records {
            guard let meal = MealKind(rawValue: record.meal) else { continue }
            let draft = MealDraft(name: record.name, serving: record.serving ?? "", quantity: record.quantity,
                                  macros: MealMacros(protein: record.protein, fat: record.fat,
                                                     carb: record.carb, kcal: record.kcal))
            let updatedAt = record.updatedAt ?? .distantPast
            if let entry = byID[record.id] {
                guard updatedAt > entry.updatedAt else { continue }
                entry.dayKey = record.day
                entry.meal = meal
                entry.draft = draft
                entry.updatedAt = updatedAt
            } else {
                context.insert(MealEntry(id: record.id, dayKey: record.day, meal: meal, draft: draft,
                                         createdAt: record.createdAt ?? updatedAt, updatedAt: updatedAt))
            }
            changed += 1
        }
        return changed
    }

    private static func applyBody(_ records: [MealBackupFile.BodyRecord], context: ModelContext) throws -> Int {
        var byDay: [String: MealBodyRecord] = [:]
        for item in try context.fetch(FetchDescriptor<MealBodyRecord>()) { byDay[item.dayKey] = item }
        var changed = 0
        for record in records {
            let updatedAt = record.updatedAt ?? .distantPast
            if let item = byDay[record.day] {
                guard updatedAt > item.updatedAt else { continue }
                item.weightKg = record.weightKg
                item.bodyFatPct = record.bodyFatPct
                item.updatedAt = updatedAt
            } else {
                context.insert(MealBodyRecord(dayKey: record.day, weightKg: record.weightKg,
                                              bodyFatPct: record.bodyFatPct, updatedAt: updatedAt))
            }
            changed += 1
        }
        return changed
    }

    private static func applyTasks(_ records: [MealBackupFile.TaskRecord], context: ModelContext) throws -> Int {
        var byID: [String: MealTask] = [:]
        for task in try context.fetch(FetchDescriptor<MealTask>()) { byID[task.id] = task }
        var changed = 0
        for record in records {
            let updatedAt = record.updatedAt ?? .distantPast
            if let task = byID[record.id] {
                guard updatedAt > task.updatedAt else { continue }
                task.title = record.title ?? ""
                task.perWeek = record.perWeek ?? 0
                task.isHidden = record.hidden ?? false
                task.updatedAt = updatedAt
            } else {
                context.insert(MealTask(id: record.id, title: record.title ?? "", perWeek: record.perWeek ?? 0,
                                        isHidden: record.hidden ?? false, updatedAt: updatedAt))
            }
            changed += 1
        }
        return changed
    }

    private static func applyChecks(_ records: [MealBackupFile.CheckRecord], context: ModelContext) throws -> Int {
        var existing = Set(try context.fetch(FetchDescriptor<MealTaskCheck>())
            .map { MealBackupFile.CheckRecord(taskId: $0.taskID, day: $0.dayKey) })
        var changed = 0
        for record in records where existing.insert(record).inserted {
            context.insert(MealTaskCheck(taskID: record.taskId, dayKey: record.day))
            changed += 1
        }
        return changed
    }

    private static func applyDayTargets(_ records: [MealBackupFile.DayTargetRecord],
                                        context: ModelContext) throws -> Int {
        var existing = Set(try context.fetch(FetchDescriptor<MealDayTarget>()).map(\.dayKey))
        var changed = 0
        for record in records where existing.insert(record.day).inserted {
            context.insert(MealDayTarget(dayKey: record.day,
                                         target: MealMacros(protein: record.protein, fat: record.fat,
                                                            carb: record.carb, kcal: record.kcal)))
            changed += 1
        }
        return changed
    }

    // MARK: 1 行ずつの確認。Web 版（src/meal/records.ts）と同じ決まり

    nonisolated static func isDay(_ key: String) -> Bool {
        // 「2026-02-30」のような無い日は、Date に直してから戻すと別の日になる
        guard let date = DayKey.date(from: key) else { return false }
        return DayKey.make(date) == key
    }

    nonisolated static func isMacros(_ protein: Double, _ fat: Double, _ carb: Double, _ kcal: Double) -> Bool {
        [protein, fat, carb].allSatisfy { (0...MealNumber.maxMacro).contains($0) }
            && (0...MealNumber.maxKcal).contains(kcal)
    }

    nonisolated static func isValid(_ e: MealBackupFile.EntryRecord) -> Bool {
        !e.id.isEmpty && isDay(e.day) && MealKind(rawValue: e.meal) != nil
            && !e.name.trimmingCharacters(in: .whitespaces).isEmpty
            && (0.01...MealNumber.maxQuantity).contains(e.quantity)
            && isMacros(e.protein, e.fat, e.carb, e.kcal)
    }

    nonisolated static func isValid(_ b: MealBackupFile.BodyRecord) -> Bool {
        isDay(b.day) && (b.weightKg != nil || b.bodyFatPct != nil)
            && (b.weightKg.map { (25...300).contains($0) } ?? true)
            && (b.bodyFatPct.map { (3...70).contains($0) } ?? true)
    }

    nonisolated static func isValid(_ t: MealBackupFile.TaskRecord) -> Bool {
        let hasTitle = !(t.title ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        return !t.id.isEmpty && (hasTitle || MealTaskList.isBuiltin(t.id)) && (0...7).contains(t.perWeek ?? 0)
    }

    nonisolated static func values(from r: MealBackupFile.ProfileRecord) -> MealProfileValues? {
        guard let sex = MealSex(rawValue: r.sex) else { return nil }
        let known = MealFoods.avoidable.map(\.name)
        let values = MealProfileValues(sex: sex, age: r.age, heightCm: r.heightCm, weightKg: r.weightKg,
                                       bodyFatPct: r.bodyFatPct, activity: r.activity, goalRate: r.goalRate,
                                       proteinPerKg: r.proteinPerKg, adjustKcal: r.adjustKcal ?? 0,
                                       avoid: known.filter { (r.avoid ?? []).contains($0) })
        return values.isValid ? values : nil
    }

    /// Web 版と同じ「2026-12-31T03:00:00.000Z」の形
    nonisolated private static func isoFormatter(fractional: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return formatter
    }
}
