import SwiftData
import XCTest
@testable import HabitApp

@MainActor
final class BackupTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Habit.self, HabitLog.self, configurations: config)
        return ModelContext(container)
    }

    private func seed(_ context: ModelContext) -> Habit {
        let habit = Habit(name: "朝のストレッチ", hour: 7, minute: 0)
        context.insert(habit)
        context.insert(HabitLog(habit: habit, dayKey: "2026-12-27"))
        context.insert(HabitLog(habit: habit, dayKey: "2026-12-28"))
        try? context.save()
        return habit
    }

    func testExportThenImportIntoEmptyStore() throws {
        let source = try makeContext()
        _ = seed(source)
        let data = try BackupService.encode(try BackupService.makeFile(context: source))

        let target = try makeContext()
        let preview = BackupService.preview(try BackupService.decode(data))
        XCTAssertEqual(preview.habitCount, 1)
        XCTAssertEqual(preview.logCount, 2)
        let result = try BackupService.apply(preview, mode: .merge, context: target)
        XCTAssertEqual(result.addedHabits, 1)
        XCTAssertEqual(result.addedLogs, 2)
    }

    func testMergeDoesNotDuplicate() throws {
        let context = try makeContext()
        let habit = seed(context)
        let data = try BackupService.encode(try BackupService.makeFile(context: context))
        // 書き出したあとに1日分増やしてから、同じファイルを読み込む
        context.insert(HabitLog(habit: habit, dayKey: "2026-12-29"))
        try context.save()

        let preview = BackupService.preview(try BackupService.decode(data))
        let result = try BackupService.apply(preview, mode: .merge, context: context)
        XCTAssertEqual(result.addedHabits, 0)
        XCTAssertEqual(result.addedLogs, 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<HabitLog>()), 3)
    }

    func testReplaceRemovesCurrentData() throws {
        let context = try makeContext()
        let habit = seed(context)
        let data = try BackupService.encode(try BackupService.makeFile(context: context))
        context.insert(HabitLog(habit: habit, dayKey: "2026-12-29"))
        context.insert(Habit(name: "あとで足した習慣", hour: 21, minute: 0))
        try context.save()

        let preview = BackupService.preview(try BackupService.decode(data))
        try BackupService.apply(preview, mode: .replace, context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Habit>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<HabitLog>()), 2)
    }

    func testPeriodSurvivesExportAndImport() throws {
        let source = try makeContext()
        let habit = Habit(name: "30日チャレンジ", hour: 6, minute: 30, weekdays: [2, 4, 6],
                          startDayKey: "2026-12-20")
        habit.endMode = .afterCount
        habit.endCount = 30
        let other = Habit(name: "年末まで", hour: 22, minute: 0, startDayKey: "2026-12-01")
        other.endMode = .onDay
        other.endDayKey = "2026-12-31"
        source.insert(habit)
        source.insert(other)
        try source.save()
        let data = try BackupService.encode(try BackupService.makeFile(context: source))

        let target = try makeContext()
        try BackupService.apply(BackupService.preview(try BackupService.decode(data)), mode: .merge, context: target)
        let imported = try target.fetch(FetchDescriptor<Habit>())
        let challenge = try XCTUnwrap(imported.first { $0.name == "30日チャレンジ" })
        XCTAssertEqual(challenge.startDayKey, "2026-12-20")
        XCTAssertEqual(challenge.endMode, .afterCount)
        XCTAssertEqual(challenge.endCount, 30)
        let yearEnd = try XCTUnwrap(imported.first { $0.name == "年末まで" })
        XCTAssertEqual(yearEnd.endMode, .onDay)
        XCTAssertEqual(yearEnd.endDayKey, "2026-12-31")
    }

    /// 期間の項目が無い版1のファイルは、作成日かいちばん古い記録の日を開始日にし、終わりなしで読む
    func testVersion1FileGetsStartDay() throws {
        let json = #"""
        { "format": "habit-backup", "version": 1, "exportedAt": "2026-12-29T17:00:00+09:00",
          "habits": [
            { "id": "11111111-1111-1111-1111-111111111111", "name": "読書", "hour": 21, "minute": 0,
              "weekdays": [1,2,3,4,5,6,7], "sortOrder": 0, "createdAt": "2026-12-29T09:00:00+09:00" },
            { "id": "22222222-2222-2222-2222-222222222222", "name": "散歩", "hour": 7, "minute": 0,
              "weekdays": [1,2,3,4,5,6,7], "sortOrder": 1, "createdAt": "2026-12-29T09:00:00+09:00" } ],
          "logs": [ { "habitID": "11111111-1111-1111-1111-111111111111", "dayKey": "2026-12-27",
                      "completedAt": "2026-12-27T21:05:00+09:00" } ] }
        """#
        let context = try makeContext()
        let preview = BackupService.preview(try BackupService.decode(Data(json.utf8)))
        XCTAssertEqual(preview.habitCount, 2)
        try BackupService.apply(preview, mode: .merge, context: context)
        let habits = try context.fetch(FetchDescriptor<Habit>())
        let reading = try XCTUnwrap(habits.first { $0.name == "読書" })
        XCTAssertEqual(reading.startDayKey, "2026-12-27")
        XCTAssertEqual(reading.endMode, .never)
        let walk = try XCTUnwrap(habits.first { $0.name == "散歩" })
        XCTAssertEqual(walk.startDayKey, DayKey.make(walk.createdAt))
    }

    func testSkipsHabitsWithBrokenPeriod() throws {
        func habit(_ extra: String) -> String {
            #"{ "id": "\#(UUID().uuidString)", "name": "x", "hour": 7, "minute": 0, "weekdays": [1], "sortOrder": 0, \#(extra) }"#
        }
        let rows = [
            habit(#""startDay": "2026-12-01""#),           // 取り込める
            habit(#""startDay": "abc""#),                  // 日付の形が違う
            habit(#""endMode": "count", "endCount": 0"#),  // 回数が0
            habit(#""endMode": "weekly""#),                // 知らない終わり方
        ]
        let json = #"{ "format": "habit-backup", "version": 2, "exportedAt": "2026-12-29T17:00:00+09:00", "logs": [], "habits": ["#
            + rows.joined(separator: ",") + "] }"
        let preview = BackupService.preview(try BackupService.decode(Data(json.utf8)))
        XCTAssertEqual(preview.habitCount, 1)
        XCTAssertEqual(preview.skippedCount, 3)
    }

    /// 開始日を一度保存したら、いちばん古い記録を外しても動かない
    func testFillMissingStartDaysFixesTheStart() throws {
        let context = try makeContext()
        let habit = seed(context)   // 記録は 12/27 と 12/28
        habit.startDayKey = nil
        try context.save()
        let store = HabitStore(context: context)
        store.fillMissingStartDays()
        XCTAssertEqual(habit.startDayKey, min("2026-12-27", DayKey.make(habit.createdAt)))
        store.toggle(habit, on: "2026-12-27")
        XCTAssertEqual(habit.effectiveStartKey, min("2026-12-27", DayKey.make(habit.createdAt)))
    }

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try BackupService.decode(Data("not json".utf8)))
        XCTAssertThrowsError(try BackupService.decode(Data(#"{"format":"other","version":1}"#.utf8)))
        XCTAssertThrowsError(try BackupService.decode(Data(#"{"format":"habit-backup","version":99}"#.utf8)))
    }
}
