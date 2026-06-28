import XCTest
@testable import UsageCore

final class ResetTimeParserTests: XCTestCase {

    private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0, tz: String = "Asia/Jerusalem") -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: tz)!
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testTimeOnly_FutureToday() {
        // now: Apr 17 2026 03:00 Jerusalem; reset "5am (Asia/Jerusalem)" → today 5am
        let now = date(year: 2026, month: 4, day: 17, hour: 3)
        let result = ResetTimeParser.parse("5am (Asia/Jerusalem)", now: now)
        XCTAssertEqual(result, date(year: 2026, month: 4, day: 17, hour: 5))
    }

    func testTimeOnly_AlreadyPassedToday_RollsToTomorrow() {
        // now: Apr 17 2026 09:00 Jerusalem; reset "5am" already passed → tomorrow 5am
        let now = date(year: 2026, month: 4, day: 17, hour: 9)
        let result = ResetTimeParser.parse("5am (Asia/Jerusalem)", now: now)
        XCTAssertEqual(result, date(year: 2026, month: 4, day: 18, hour: 5))
    }

    func testTimeOnly_Midnight() {
        let now = date(year: 2026, month: 4, day: 17, hour: 23, minute: 30)
        let result = ResetTimeParser.parse("12am (Asia/Jerusalem)", now: now)
        XCTAssertEqual(result, date(year: 2026, month: 4, day: 18, hour: 0))
    }

    func testTimeOnly_Noon() {
        let now = date(year: 2026, month: 4, day: 17, hour: 9)
        let result = ResetTimeParser.parse("12pm (Asia/Jerusalem)", now: now)
        XCTAssertEqual(result, date(year: 2026, month: 4, day: 17, hour: 12))
    }

    func testDateAndTime_FutureSameYear() {
        let now = date(year: 2026, month: 4, day: 17, hour: 9)
        let result = ResetTimeParser.parse("Apr 24 at 12am (Asia/Jerusalem)", now: now)
        XCTAssertEqual(result, date(year: 2026, month: 4, day: 24, hour: 0))
    }

    func testDateAndTime_RollsToNextYearIfPast() {
        // now: Dec 30 2026; reset "Jan 5 at 12am" → 2027
        let now = date(year: 2026, month: 12, day: 30, hour: 9)
        let result = ResetTimeParser.parse("Jan 5 at 12am (Asia/Jerusalem)", now: now)
        XCTAssertEqual(result, date(year: 2027, month: 1, day: 5, hour: 0))
    }

    func testDateAndTime_OneAM() {
        let now = date(year: 2026, month: 4, day: 17, hour: 9)
        let result = ResetTimeParser.parse("Apr 24 at 1am (Asia/Jerusalem)", now: now)
        XCTAssertEqual(result, date(year: 2026, month: 4, day: 24, hour: 1))
    }

    func testGarbageInput_ReturnsNil() {
        XCTAssertNil(ResetTimeParser.parse("not a time at all"))
        XCTAssertNil(ResetTimeParser.parse(""))
        XCTAssertNil(ResetTimeParser.parse("5am"))               // missing TZ
        XCTAssertNil(ResetTimeParser.parse("5am (Mars/Olympus)"))  // bad TZ
    }
}
