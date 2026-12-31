import SwiftData
import XCTest
@testable import HabitApp

@MainActor
final class MealBackupTests: XCTestCase {
    /// Web 版が実際に書き出したファイル
    private let webFile = """
        {
          "format": "meal-backup",
          "version": 1,
          "exportedAt": "2026-12-31T03:00:00.000Z",
          "profile": {
            "sex": "male",
            "age": 35,
            "heightCm": 170,
            "weightKg": 70,
            "bodyFatPct": null,
            "activity": 1.65,
            "goalRate": -0.15,
            "proteinPerKg": 2,
            "adjustKcal": 0,
            "avoid": [
              "卵"
            ],
            "updatedAt": "2026-12-31T03:00:00.000Z"
          },
          "entries": [
            {
              "id": "e1",
              "day": "2026-12-31",
              "meal": "lunch",
              "name": "鮭おにぎり",
              "serving": "1個",
              "quantity": 2,
              "protein": 4.5,
              "fat": 1.2,
              "carb": 38,
              "kcal": 181,
              "createdAt": "2026-12-31T03:00:00.000Z",
              "updatedAt": "2026-12-31T03:00:00.000Z"
            }
          ],
          "body": [
            {
              "day": "2026-12-31",
              "weightKg": 70.2,
              "bodyFatPct": null,
              "updatedAt": "2026-12-31T03:00:00.000Z"
            }
          ],
          "checks": [
            {
              "taskId": "steps",
              "day": "2026-12-31"
            }
          ],
          "tasks": [
            {
              "id": "c1",
              "title": "水を2L飲む",
              "perWeek": 0,
              "hidden": false,
              "updatedAt": "2026-12-31T03:00:00.000Z"
            }
          ],
          "dayTargets": [
            {
              "day": "2026-12-31",
              "protein": 140,
              "fat": 60,
              "carb": 265,
              "kcal": 2160
            }
          ]
        }
        """

    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: MealEntry.self, MealProfile.self, MealBodyRecord.self,
            MealTaskCheck.self, MealTask.self, MealDayTarget.self,
            configurations: config
        )
        return ModelContext(container)
    }

    private func read(_ text: String) throws -> MealBackupPreview { try MealBackupService.read(Data(text.utf8)) }

    func testReadsFileFromWeb() throws {
        let context = try makeContext()
        let preview = try read(webFile)
        XCTAssertEqual(preview.skippedCount, 0)
        XCTAssertEqual(try MealBackupService.apply(preview, mode: .merge, context: context), 6)

        let entry = try XCTUnwrap(try context.fetch(FetchDescriptor<MealEntry>()).first)
        XCTAssertEqual(entry.name, "鮭おにぎり")
        XCTAssertEqual(entry.meal, .lunch)
        XCTAssertEqual(entry.total.protein, 9)
        let profile = try XCTUnwrap(MealStore(context: context).profile())
        XCTAssertEqual(profile.values.avoid, ["卵"])
        XCTAssertNil(profile.values.bodyFatPct)
    }

    func testExportThenImportKeepsEverything() throws {
        let source = try makeContext()
        try MealBackupService.apply(try read(webFile), mode: .merge, context: source)
        let data = try MealBackupService.encode(try MealBackupService.makeFile(context: source))
        let preview = try MealBackupService.read(data)
        XCTAssertEqual(preview.skippedCount, 0)
        XCTAssertEqual(try MealBackupService.apply(preview, mode: .replace, context: try makeContext()), 6)
        // 同じファイルを重ねても増えない
        XCTAssertEqual(try MealBackupService.apply(preview, mode: .merge, context: source), 0)
    }

    func testMergeKeepsNewerEntry() throws {
        let context = try makeContext()
        try MealBackupService.apply(try read(webFile), mode: .merge, context: context)
        let newer = webFile
            .replacingOccurrences(of: "\"quantity\": 2", with: "\"quantity\": 1")
            .replacingOccurrences(of: "2026-12-31T03:00:00.000Z", with: "2026-12-31T04:00:00Z")
        try MealBackupService.apply(try read(newer), mode: .merge, context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealEntry>()).map(\.quantity), [1])
        // 古いファイルを読み直しても、新しい方が残る
        try MealBackupService.apply(try read(webFile), mode: .merge, context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealEntry>()).map(\.quantity), [1])
    }

    func testSkipsBrokenRows() throws {
        let broken = webFile
            .replacingOccurrences(of: "\"meal\": \"lunch\"", with: "\"meal\": \"brunch\"")
            .replacingOccurrences(of: "\"weightKg\": 70.2", with: "\"weightKg\": \"70.2\"")
        let preview = try read(broken)
        XCTAssertTrue(preview.file.entries.isEmpty)
        XCTAssertTrue(preview.file.body.isEmpty)
        XCTAssertEqual(preview.skippedCount, 2)
        XCTAssertFalse(MealBackupService.isDay("2026-02-30"))
    }

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try read("not json"))
        XCTAssertThrowsError(try read(#"{"format":"habit-backup","version":2}"#))
        XCTAssertThrowsError(try read(#"{"format":"meal-backup","version":99}"#))
    }

    func testStoreKeepsOneRecordPerDay() throws {
        let context = try makeContext()
        let store = MealStore(context: context)
        let day = "2026-12-31"
        store.saveBody(dayKey: day, weightKg: 70, bodyFatPct: nil)
        store.saveBody(dayKey: day, weightKg: 69.8, bodyFatPct: 20)
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealBodyRecord>()).map(\.weightKg), [69.8])
        store.saveBody(dayKey: day, weightKg: nil, bodyFatPct: nil)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealBodyRecord>()), 0)

        let draft = MealDraft(name: "卵", quantity: 2, macros: MealMacros(protein: 6.1, fat: 5.1, carb: 0.2, kcal: 71))
        let added = store.add([draft, draft], meal: .breakfast, dayKey: day, todayKey: day)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealDayTarget>()), 1)
        store.delete(entryIDs: added.map(\.id))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealEntry>()), 0)
    }

    func testChecksAndHiddenTasks() throws {
        let context = try makeContext()
        let store = MealStore(context: context)
        let steps = try XCTUnwrap(MealTaskList.builtin.first { $0.id == "steps" })
        store.toggleCheck(steps, on: "2026-12-30")
        store.toggleCheck(steps, on: "2026-12-31")
        store.toggleCheck(steps, on: "2026-12-31")
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealTaskCheck>()).map(\.dayKey), ["2026-12-30"])

        // 1 回だけの項目は、別の日からでも外せる
        let photo = try XCTUnwrap(MealTaskList.builtin.first { $0.id == "photo" })
        store.toggleCheck(photo, on: "2026-12-01")
        store.toggleCheck(photo, on: "2026-12-31")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealTaskCheck>()), 1)

        store.hide(steps)
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealTask>()).map(\.isHidden), [true])
        store.restoreHiddenTasks()
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealTask>()).map(\.isHidden), [false])
    }
}
