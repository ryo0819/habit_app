import XCTest
@testable import HabitApp

/// 開始日・終わり方・曜日から、どの日を管理するかと進み具合を確かめる
final class HabitScheduleTests: XCTestCase {
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    private func day(_ key: String) -> Date { DayKey.date(from: key, calendar: tokyo)! }
    private let everyDay = [1, 2, 3, 4, 5, 6, 7]
    /// 月・水・金
    private let mwf = [2, 4, 6]

    private func schedule(_ weekdays: [Int], start: String, end: HabitSchedule.End = .never) -> HabitSchedule {
        HabitSchedule(weekdays: weekdays, startKey: start, end: end, calendar: tokyo)
    }

    func testDaysBeforeStartAreNotScheduled() {
        let s = schedule(everyDay, start: "2026-12-30")
        XCTAssertFalse(s.isScheduled(on: day("2026-12-29"), calendar: tokyo))
        XCTAssertTrue(s.isScheduled(on: day("2026-12-30"), calendar: tokyo))
        XCTAssertTrue(s.isScheduled(on: day("2027-06-01"), calendar: tokyo))
        XCTAssertNil(s.lastKey)
        XCTAssertEqual(s.status(asOf: day("2026-12-29"), calendar: tokyo), .notStarted)
        XCTAssertEqual(s.status(asOf: day("2026-12-30"), calendar: tokyo), .active)
    }

    func testWeekdaysStillApply() {
        let s = schedule(mwf, start: "2026-12-30")
        XCTAssertTrue(s.isScheduled(on: day("2026-12-30"), calendar: tokyo))   // 水
        XCTAssertFalse(s.isScheduled(on: day("2026-12-31"), calendar: tokyo))  // 木
        XCTAssertTrue(s.isScheduled(on: day("2027-01-01"), calendar: tokyo))   // 金
    }

    func testEndOnDayIncludesThatDay() {
        let s = schedule(everyDay, start: "2026-12-30", end: .onDay("2027-01-05"))
        XCTAssertEqual(s.lastKey, "2027-01-05")
        XCTAssertTrue(s.isScheduled(on: day("2027-01-05"), calendar: tokyo))
        XCTAssertFalse(s.isScheduled(on: day("2027-01-06"), calendar: tokyo))
        XCTAssertEqual(s.status(asOf: day("2027-01-05"), calendar: tokyo), .active)
        XCTAssertEqual(s.status(asOf: day("2027-01-06"), calendar: tokyo), .finished)
    }

    func testEndAfterCountCountsScheduledDays() {
        XCTAssertEqual(schedule(everyDay, start: "2026-12-30", end: .afterCount(3)).lastKey, "2027-01-01")
        XCTAssertEqual(schedule(everyDay, start: "2026-12-30", end: .afterCount(1)).lastKey, "2026-12-30")
        // 月水金で、水曜はじまり：12/30, 1/1, 1/4, 1/6
        XCTAssertEqual(schedule(mwf, start: "2026-12-30", end: .afterCount(4)).lastKey, "2027-01-06")
        // 週を飛ばす計算でも、1日ずつ数えたのと同じになる
        XCTAssertEqual(schedule(mwf, start: "2026-12-30", end: .afterCount(10)).lastKey, "2027-01-20")
        // 予定日でない木曜はじまり：1/1, 1/4, 1/6, 1/8
        XCTAssertEqual(schedule(mwf, start: "2026-12-31", end: .afterCount(1)).lastKey, "2027-01-01")
        XCTAssertEqual(schedule(mwf, start: "2026-12-31", end: .afterCount(4)).lastKey, "2027-01-08")
    }

    func testScheduledCount() {
        let s = schedule(mwf, start: "2026-12-30")
        // 12/30, 1/1, 1/4, 1/6, 1/8
        XCTAssertEqual(s.scheduledCount(fromKey: "2026-12-30", throughKey: "2027-01-10", calendar: tokyo), 5)
        // 開始日より前から数えても、開始日より前は入らない
        XCTAssertEqual(s.scheduledCount(fromKey: "2026-12-01", throughKey: "2027-01-10", calendar: tokyo), 5)
        XCTAssertEqual(s.scheduledCount(fromKey: "2026-12-01", throughKey: "2026-12-29", calendar: tokyo), 0)
        // 最後の日より後も入らない
        let ending = schedule(mwf, start: "2026-12-30", end: .onDay("2027-01-04"))
        XCTAssertEqual(ending.scheduledCount(fromKey: "2026-12-30", throughKey: "2027-12-31", calendar: tokyo), 3)
    }

    func testOccurrences() {
        let s = schedule(mwf, start: "2026-12-31")
        XCTAssertEqual(s.occurrences(from: day("2026-12-29"), limit: 3, calendar: tokyo).map { DayKey.make($0, calendar: tokyo) },
                       ["2027-01-01", "2027-01-04", "2027-01-06"])
        let ending = schedule(mwf, start: "2026-12-31", end: .onDay("2027-01-04"))
        XCTAssertEqual(ending.occurrences(from: day("2026-12-29"), limit: 5, calendar: tokyo).map { DayKey.make($0, calendar: tokyo) },
                       ["2027-01-01", "2027-01-04"])
    }

    func testProgressIgnoresDaysBeforeStart() {
        let s = schedule(everyDay, start: "2026-12-25")
        var done: Set<String> = ["2026-12-24", "2026-12-25", "2026-12-26", "2026-12-28", "2026-12-29"]
        var p = s.progress(doneKeys: done, today: day("2026-12-30"), calendar: tokyo)
        XCTAssertEqual(p.status, .active)
        XCTAssertEqual(p.scheduledSoFar, 6)   // 12/25〜12/30
        XCTAssertEqual(p.doneSoFar, 4)        // 12/24 は開始日より前なので数えない
        XCTAssertEqual(p.streak, 2)           // 今日はまだなので、昨日まで（12/28, 12/29）
        XCTAssertEqual(p.rate!, 4.0 / 6.0, accuracy: 0.0001)
        XCTAssertNil(p.total)
        XCTAssertNil(p.remaining)

        done.insert("2026-12-30")
        p = s.progress(doneKeys: done, today: day("2026-12-30"), calendar: tokyo)
        XCTAssertEqual(p.streak, 3)
    }

    func testStreakSkipsDaysThatAreNotScheduled() {
        // 月水金。12/30(水) 1/1(金) 1/4(月) を完了、今日は 1/5(火)
        let s = schedule(mwf, start: "2026-12-30")
        let p = s.progress(doneKeys: ["2026-12-30", "2027-01-01", "2027-01-04"], today: day("2027-01-05"), calendar: tokyo)
        XCTAssertEqual(p.scheduledSoFar, 3)
        XCTAssertEqual(p.streak, 3)
    }

    func testProgressWithCount() {
        let s = schedule(everyDay, start: "2026-12-25", end: .afterCount(10))
        XCTAssertEqual(s.lastKey, "2027-01-03")
        let p = s.progress(doneKeys: [], today: day("2026-12-30"), calendar: tokyo)
        XCTAssertEqual(p.total, 10)
        XCTAssertEqual(p.scheduledSoFar, 6)
        XCTAssertEqual(p.remaining, 4)
        XCTAssertEqual(p.streak, 0)
    }

    func testFinishedHabitKeepsItsRecord() {
        let s = schedule(everyDay, start: "2026-12-20", end: .onDay("2026-12-25"))
        let p = s.progress(doneKeys: ["2026-12-23", "2026-12-24", "2026-12-25", "2026-12-28"],
                           today: day("2026-12-30"), calendar: tokyo)
        XCTAssertEqual(p.status, .finished)
        XCTAssertEqual(p.scheduledSoFar, 6)   // 12/20〜12/25
        XCTAssertEqual(p.doneSoFar, 3)        // 12/28 は最後の日より後なので数えない
        XCTAssertEqual(p.streak, 3)           // 最後の日からさかのぼる
        XCTAssertEqual(p.remaining, 0)
    }

    func testNotStartedYet() {
        let s = schedule(everyDay, start: "2027-01-05")
        let p = s.progress(doneKeys: [], today: day("2026-12-30"), calendar: tokyo)
        XCTAssertEqual(p.status, .notStarted)
        XCTAssertEqual(p.scheduledSoFar, 0)
        XCTAssertNil(p.rate)
        XCTAssertEqual(p.streak, 0)
    }
}

/// 期間によって、通知をくり返しにするか1回ずつにするか
final class NotificationPlanTests: XCTestCase {
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    /// 2026-12-29（火）15:30
    private var now: Date {
        tokyo.date(bySettingHour: 15, minute: 30, second: 0, of: DayKey.date(from: "2026-12-29", calendar: tokyo)!)!
    }

    private func plan(_ weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7], start: String, end: HabitSchedule.End = .never,
                      hour: Int = 7, archived: Bool = false) -> NotificationPlan {
        NotificationScheduler.plan(
            schedule: HabitSchedule(weekdays: weekdays, startKey: start, end: end, calendar: tokyo),
            hour: hour, minute: 0, isArchived: archived, now: now, calendar: tokyo)
    }

    private func days(_ plan: NotificationPlan) -> [String] {
        guard case .once(let list) = plan else { return [] }
        return list.map { String(format: "%04d-%02d-%02d %02d", $0.year ?? 0, $0.month ?? 0, $0.day ?? 0, $0.hour ?? 0) }
    }

    func testStartedWithoutEndRepeatsLikeBefore() {
        XCTAssertEqual(plan(start: "2026-12-01"), .repeating(weekdays: nil))
        XCTAssertEqual(plan([6, 2, 4], start: "2026-12-01"), .repeating(weekdays: [2, 4, 6]))
        // 終わりがまだ先（予定日が7回より多く残る）なら、くり返しのまま
        XCTAssertEqual(plan(start: "2026-12-01", end: .onDay("2027-03-01")), .repeating(weekdays: nil))
    }

    func testFutureStartUsesOneOffNotifications() {
        let p = plan(start: "2027-01-05")
        XCTAssertEqual(days(p).count, NotificationScheduler.onceLimit)
        XCTAssertEqual(days(p).first, "2027-01-05 07")
    }

    func testEndingSoonUsesOneOffNotifications() {
        // 今日の 7:00 は過ぎているので、明日から最後の日まで
        XCTAssertEqual(days(plan(start: "2026-12-01", end: .onDay("2027-01-02"))),
                       ["2026-12-30 07", "2026-12-31 07", "2027-01-01 07", "2027-01-02 07"])
        // 今日のまだ来ていない時刻は入る
        XCTAssertEqual(days(plan(start: "2026-12-01", end: .onDay("2026-12-31"), hour: 21)),
                       ["2026-12-29 21", "2026-12-30 21", "2026-12-31 21"])
    }

    func testFinishedOrArchivedSchedulesNothing() {
        XCTAssertEqual(plan(start: "2026-12-01", end: .onDay("2026-12-28")), .none)
        XCTAssertEqual(plan(start: "2026-12-01", end: .onDay("2026-12-29")), .none)   // 今日の7:00は過ぎた
        XCTAssertEqual(plan(start: "2026-12-01", archived: true), .none)
    }
}
