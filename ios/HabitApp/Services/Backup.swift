import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// 書き出しファイルの中身。JSON で、人が読んでも分かる形にしている。
///
/// ```json
/// { "format": "habit-backup", "version": 2, "exportedAt": "2026-12-29T17:00:00+09:00",
///   "habits": [{ "id": "…", "name": "朝のストレッチ", "hour": 7, "minute": 0,
///                "weekdays": [1,2,3,4,5,6,7], "sortOrder": 0,
///                "startDay": "2026-12-29", "endMode": "count", "endCount": 30 }],
///   "logs":   [{ "habitID": "…", "dayKey": "2026-12-28", "completedAt": "2026-12-28T07:05:12+09:00" }] }
/// ```
/// 形を変えるときは version を上げ、古い版も読めるようにする。
/// - version 1：期間の項目なし（読み込むと、開始日は作成日かいちばん古い記録の日、終わりなし）
/// - version 2：startDay・endMode（"never" / "date" / "count"）・endDay・endCount を追加
struct BackupFile: Codable, Equatable {
    static let formatName = "habit-backup"
    static let currentVersion = 2

    var format: String = formatName
    var version: Int = currentVersion
    var exportedAt: Date
    var habits: [HabitRecord]
    var logs: [LogRecord]

    struct HabitRecord: Codable, Equatable {
        var id: UUID
        var name: String
        var hour: Int
        var minute: Int
        var weekdays: [Int]
        var sortOrder: Int
        var isArchived: Bool?
        var createdAt: Date?
        // version 2 から
        var startDay: String?
        var endMode: String?
        var endDay: String?
        var endCount: Int?
    }

    struct LogRecord: Codable, Equatable {
        var habitID: UUID
        var dayKey: String
        var completedAt: Date
    }
}

enum BackupError: LocalizedError {
    case unreadable
    case notBackup
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unreadable: "ファイルを読めませんでした。書き出したJSONファイルを選んでください。"
        case .notBackup: "このアプリの書き出しファイルではないようです。"
        case .unsupportedVersion(let v): "対応していない版（\(v)）のファイルです。アプリを更新してください。"
        }
    }
}

/// 読み込む前に見せる中身の要約
struct BackupPreview {
    let file: BackupFile
    let habitCount: Int
    let logCount: Int
    /// 形がおかしくて取り込まない行の数
    let skippedCount: Int
    let firstDay: String?
    let lastDay: String?
}

enum ImportMode {
    /// 今あるものはそのまま、ファイルにだけあるものを足す
    case merge
    /// 今のデータを消して、ファイルの中身にする
    case replace
}

struct ImportResult {
    let addedHabits: Int
    let addedLogs: Int
}

@MainActor
enum BackupService {
    // MARK: 書き出し

    static func makeFile(context: ModelContext, now: Date = .now) throws -> BackupFile {
        let habits = try context.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortOrder)]))
        let logs = try context.fetch(FetchDescriptor<HabitLog>(sortBy: [SortDescriptor(\.dayKey)]))
        return BackupFile(
            exportedAt: now,
            habits: habits.map {
                .init(id: $0.id, name: $0.name, hour: $0.reminderHour, minute: $0.reminderMinute,
                      weekdays: $0.weekdays, sortOrder: $0.sortOrder,
                      isArchived: $0.isArchived, createdAt: $0.createdAt,
                      startDay: $0.effectiveStartKey, endMode: endModeName($0.endMode),
                      endDay: $0.endDayKey, endCount: $0.endCount)
            },
            logs: logs.compactMap { log in
                guard let id = log.habit?.id else { return nil }
                return .init(habitID: id, dayKey: log.dayKey, completedAt: log.completedAt)
            }
        )
    }

    /// 画面に関わらない処理なので MainActor から外している（JSONEncoder の日付変換クロージャから呼ぶため）
    nonisolated static func encode(_ file: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(isoFormatter().string(from: date))
        }
        return try encoder.encode(file)
    }

    // MARK: 読み込み

    nonisolated static func decode(_ data: Data) throws -> BackupFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let text = try c.decode(String.self)
            let plain = isoFormatter()
            let fractional = isoFormatter()
            fractional.formatOptions.insert(.withFractionalSeconds)
            if let date = plain.date(from: text) ?? fractional.date(from: text) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "日時の形が違います: \(text)")
        }
        // まず format と version だけ見て、別のファイルや新しすぎる版をはじく
        struct Header: Decodable { var format: String?; var version: Int? }
        guard let header = try? decoder.decode(Header.self, from: data) else { throw BackupError.unreadable }
        guard header.format == BackupFile.formatName else { throw BackupError.notBackup }
        guard let version = header.version, version <= BackupFile.currentVersion else {
            throw BackupError.unsupportedVersion(header.version ?? 0)
        }
        do {
            return try decoder.decode(BackupFile.self, from: data)
        } catch {
            throw BackupError.unreadable
        }
    }

    /// 取り込める行だけを残した要約を作る
    nonisolated static func preview(_ file: BackupFile) -> BackupPreview {
        let validHabits = file.habits.filter(isValid)
        let ids = Set(validHabits.map(\.id))
        let validLogs = file.logs.filter { ids.contains($0.habitID) && DayKey.date(from: $0.dayKey) != nil }
        let days = validLogs.map(\.dayKey).sorted()
        var cleaned = file
        cleaned.habits = validHabits
        cleaned.logs = validLogs
        return BackupPreview(
            file: cleaned,
            habitCount: validHabits.count,
            logCount: validLogs.count,
            skippedCount: (file.habits.count - validHabits.count) + (file.logs.count - validLogs.count),
            firstDay: days.first,
            lastDay: days.last
        )
    }

    /// 取り込む。終わったら通知を予約し直す。
    @discardableResult
    static func apply(_ preview: BackupPreview, mode: ImportMode, context: ModelContext) throws -> ImportResult {
        if mode == .replace {
            try context.delete(model: HabitLog.self)
            try context.delete(model: Habit.self)
        }

        var habitsByID: [UUID: Habit] = [:]
        for habit in try context.fetch(FetchDescriptor<Habit>()) { habitsByID[habit.id] = habit }
        var addedHabits = 0
        for record in preview.file.habits where habitsByID[record.id] == nil {
            let habit = Habit(id: record.id, name: record.name, hour: record.hour, minute: record.minute,
                              weekdays: record.weekdays.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : record.weekdays,
                              sortOrder: record.sortOrder, createdAt: record.createdAt ?? .now)
            habit.isArchived = record.isArchived ?? false
            habit.startDayKey = record.startDay
            habit.endMode = endMode(named: record.endMode)
            habit.endDayKey = record.endDay
            habit.endCount = record.endCount
            context.insert(habit)
            habitsByID[record.id] = habit
            addedHabits += 1
        }

        // 同じ習慣・同じ日の記録は二重にしない
        var existing = Set<String>()
        for log in try context.fetch(FetchDescriptor<HabitLog>()) {
            if let id = log.habit?.id { existing.insert("\(id.uuidString)|\(log.dayKey)") }
        }
        var addedLogs = 0
        for record in preview.file.logs {
            let key = "\(record.habitID.uuidString)|\(record.dayKey)"
            guard !existing.contains(key), let habit = habitsByID[record.habitID] else { continue }
            context.insert(HabitLog(habit: habit, dayKey: record.dayKey, completedAt: record.completedAt))
            existing.insert(key)
            addedLogs += 1
        }

        try context.save()
        // 古い版のファイルから読んだ習慣は開始日が無いので、記録を入れたあとで埋める
        HabitStore(context: context).fillMissingStartDays()
        NotificationScheduler.replaceAll(HabitStore(context: context).activeHabits())
        return ImportResult(addedHabits: addedHabits, addedLogs: addedLogs)
    }

    // MARK: -

    nonisolated private static func isValid(_ h: BackupFile.HabitRecord) -> Bool {
        !h.name.trimmingCharacters(in: .whitespaces).isEmpty
            && (0..<24).contains(h.hour) && (0..<60).contains(h.minute)
            && h.weekdays.allSatisfy { (1...7).contains($0) }
            && (h.startDay.map { DayKey.date(from: $0) != nil } ?? true)
            && (h.endDay.map { DayKey.date(from: $0) != nil } ?? true)
            && (h.endCount.map { $0 > 0 } ?? true)
            && (h.endMode.map { name in HabitEndMode.allCases.contains { endModeName($0) == name } } ?? true)
    }

    /// ファイルに書く終わり方の名前
    nonisolated private static func endModeName(_ mode: HabitEndMode) -> String {
        switch mode {
        case .never: "never"
        case .onDay: "date"
        case .afterCount: "count"
        }
    }

    nonisolated private static func endMode(named name: String?) -> HabitEndMode {
        HabitEndMode.allCases.first { endModeName($0) == name } ?? .never
    }

    /// "2026-12-29T17:00:00+09:00" の形（端末のタイムゾーン付き）
    nonisolated private static func isoFormatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = .current
        return f
    }
}

/// fileExporter / fileImporter で使う JSON ファイル
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw BackupError.unreadable }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
