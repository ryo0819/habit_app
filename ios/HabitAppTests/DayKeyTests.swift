import XCTest
@testable import HabitApp

final class DayKeyTests: XCTestCase {
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    func testMakeUsesLocalDay() {
        // 2026-12-28 15:30 UTC は東京では 12月29日 0:30
        let date = ISO8601DateFormatter().date(from: "2026-12-28T15:30:00Z")!
        XCTAssertEqual(DayKey.make(date, calendar: tokyo), "2026-12-29")
    }

    func testRoundTrip() {
        let day = DayKey.date(from: "2026-02-28", calendar: tokyo)!
        XCTAssertEqual(DayKey.make(day, calendar: tokyo), "2026-02-28")
        XCTAssertNil(DayKey.date(from: "2026/02/28", calendar: tokyo))
    }

    func testWeekStartsOnSunday() {
        let day = DayKey.date(from: "2026-12-29", calendar: tokyo)!   // 火曜
        let week = DayKey.week(containing: day, calendar: tokyo).map { DayKey.make($0, calendar: tokyo) }
        XCTAssertEqual(week.first, "2026-12-27")
        XCTAssertEqual(week.last, "2027-01-02")
    }

    func testShiftStopsAtToday() {
        let today = DayKey.date(from: "2027-01-01", calendar: tokyo)!.addingTimeInterval(9 * 3600)   // 9:00
        func shifted(_ key: String, by days: Int) -> String {
            let day = DayKey.date(from: key, calendar: tokyo)!
            return DayKey.make(DayKey.shift(day, by: days, upTo: today, calendar: tokyo), calendar: tokyo)
        }
        XCTAssertEqual(shifted("2027-01-01", by: -1), "2026-12-31")
        XCTAssertEqual(shifted("2026-12-31", by: 1), "2027-01-01")
        XCTAssertEqual(shifted("2027-01-01", by: 1), "2027-01-01")
        XCTAssertEqual(shifted("2026-12-28", by: 7), "2027-01-01")
    }
}
