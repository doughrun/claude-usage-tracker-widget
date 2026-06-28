import XCTest
@testable import UsageCore

final class DurationParserTests: XCTestCase {

    func testHoursAndMinutes() {
        XCTAssertEqual(DurationParser.parse("1hr 53m"), TimeInterval(1 * 3600 + 53 * 60))
        XCTAssertEqual(DurationParser.parse("2h 14m"), TimeInterval(2 * 3600 + 14 * 60))
    }

    func testDaysHoursMinutes() {
        XCTAssertEqual(DurationParser.parse("6d 20hr 53m"), TimeInterval(6 * 86_400 + 20 * 3600 + 53 * 60))
    }

    func testMinutesOnly() {
        XCTAssertEqual(DurationParser.parse("47m"), TimeInterval(47 * 60))
        XCTAssertEqual(DurationParser.parse("47 min"), TimeInterval(47 * 60))
    }

    func testHoursOnly() {
        XCTAssertEqual(DurationParser.parse("3hr"), TimeInterval(3 * 3600))
        XCTAssertEqual(DurationParser.parse("3 hours"), TimeInterval(3 * 3600))
    }

    func testGarbage_ReturnsNil() {
        XCTAssertNil(DurationParser.parse("nothing here"))
        XCTAssertNil(DurationParser.parse(""))
    }

    func testZeroValuesReturnNil() {
        // We treat all-zero durations as "no signal" rather than 0 seconds.
        XCTAssertNil(DurationParser.parse("0m"))
    }
}
