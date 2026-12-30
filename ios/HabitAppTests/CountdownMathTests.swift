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

    func testNextMidnights() {
        let now = tokyo.date(bySettingHour: 15, minute: 30, second: 0, of: day("2026-12-29"))!
        let midnights = CountdownMath.nextMidnights(after: now, count: 3, calendar: tokyo)
        XCTAssertEqual(midnights.map { DayKey.make($0, calendar: tokyo) },
                       ["2026-12-30", "2026-12-31", "2027-01-01"])
        XCTAssertEqual(tokyo.component(.hour, from: midnights[0]), 0)
    }
}
