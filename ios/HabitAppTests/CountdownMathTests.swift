import XCTest
@testable import HabitApp

final class CountdownMathTests: XCTestCase {
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    private func day(_ key: String) -> Date { DayKey.date(from: key, calendar: tokyo)! }

    func testYearLeftExcludesToday() {
        let p = CountdownMath.year(of: day("2026-12-27"), calendar: tokyo)
        XCTAssertEqual(p.length, 365)
        XCTAssertEqual(p.passed, 360)
        XCTAssertEqual(p.left, 4)
        XCTAssertEqual(CountdownMath.year(of: day("2026-12-31"), calendar: tokyo).left, 0)
        XCTAssertEqual(CountdownMath.year(of: day("2026-01-01"), calendar: tokyo).passed, 0)
        XCTAssertEqual(CountdownMath.year(of: day("2026-01-01"), calendar: tokyo).left, 364)
    }

    func testLeapYear() {
        let p = CountdownMath.year(of: day("2028-12-31"), calendar: tokyo)
        XCTAssertEqual(p.length, 366)
        XCTAssertEqual(p.left, 0)
    }

    func testWeekAndMonthLeft() {
        XCTAssertEqual(CountdownMath.weekLeft(day("2026-12-29"), calendar: tokyo), 4)   // 火曜 → 水〜土
        XCTAssertEqual(CountdownMath.weekLeft(day("2027-01-02"), calendar: tokyo), 0)   // 土曜
        XCTAssertEqual(CountdownMath.weekLeft(day("2026-12-27"), calendar: tokyo), 6)   // 日曜
        XCTAssertEqual(CountdownMath.monthLeft(day("2026-12-29"), calendar: tokyo), 2)
        XCTAssertEqual(CountdownMath.monthLeft(day("2027-02-28"), calendar: tokyo), 0)
    }

    func testDaysToTarget() {
        let today = day("2026-12-29")
        XCTAssertEqual(CountdownMath.days(from: today, to: day("2027-03-14"), calendar: tokyo), 75)
        XCTAssertEqual(CountdownMath.days(from: today, to: day("2026-12-30"), calendar: tokyo), 1)
        XCTAssertEqual(CountdownMath.days(from: today, to: today, calendar: tokyo), 0)
        XCTAssertEqual(CountdownMath.label(daysLeft: 75), "75日")
        XCTAssertEqual(CountdownMath.label(daysLeft: 0), "今日")
        XCTAssertEqual(CountdownMath.label(daysLeft: -3), "終了")
    }

    func testYearTimeLeft() {
        let now = tokyo.date(bySettingHour: 10, minute: 54, second: 51, of: day("2027-01-02"))!
        let time = CountdownMath.yearTimeLeft(from: now, calendar: tokyo)
        XCTAssertEqual(time, TimeLeft(days: 363, hours: 13, minutes: 5, seconds: 9))
        XCTAssertEqual(time?.clockText, "13時間05分09秒")
        XCTAssertEqual(time?.days, CountdownMath.year(of: now, calendar: tokyo).left)
        // 年が終わる1秒前と、年が変わった瞬間
        let newYear = day("2028-01-01")
        XCTAssertEqual(CountdownMath.yearTimeLeft(from: newYear.addingTimeInterval(-1), calendar: tokyo),
                       TimeLeft(days: 0, hours: 0, minutes: 0, seconds: 1))
        XCTAssertEqual(CountdownMath.yearTimeLeft(from: newYear, calendar: tokyo),
                       TimeLeft(days: 366, hours: 0, minutes: 0, seconds: 0))
    }

    func testTimeLeftToTarget() {
        let now = tokyo.date(bySettingHour: 15, minute: 30, second: 0, of: day("2026-12-29"))!
        func text(_ key: String) -> String? {
            CountdownMath.timeLeft(from: now, to: day(key), calendar: tokyo)?.text
        }
        XCTAssertEqual(text("2027-03-14"), "74日 8時間30分00秒")
        XCTAssertEqual(text("2026-12-30"), "8時間30分00秒")
        XCTAssertNil(text("2026-12-29"))   // 当日はもう0時を過ぎている
        XCTAssertNil(text("2026-12-01"))
    }

    func testNextMidnights() {
        let now = tokyo.date(bySettingHour: 15, minute: 30, second: 0, of: day("2026-12-29"))!
        let midnights = CountdownMath.nextMidnights(after: now, count: 3, calendar: tokyo)
        XCTAssertEqual(midnights.map { DayKey.make($0, calendar: tokyo) },
                       ["2026-12-30", "2026-12-31", "2027-01-01"])
        XCTAssertEqual(tokyo.component(.hour, from: midnights[0]), 0)
    }
}
