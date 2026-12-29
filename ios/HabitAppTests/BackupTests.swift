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

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try BackupService.decode(Data("not json".utf8)))
        XCTAssertThrowsError(try BackupService.decode(Data(#"{"format":"other","version":1}"#.utf8)))
        XCTAssertThrowsError(try BackupService.decode(Data(#"{"format":"habit-backup","version":99}"#.utf8)))
    }
}
