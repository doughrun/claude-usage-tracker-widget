import XCTest
@testable import UsageCore

final class ResetTimeFormatterTests: XCTestCase {

    private func date(addingHours hours: Double, to base: Date) -> Date {
        base.addingTimeInterval(hours * 3600)
    }

    func testRelativeUnder24h_HoursAndMinutes() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let resets = date(addingHours: 2.25, to: now)  // 2h 15m
        XCTAssertEqual(ResetTimeFormatter.string(for: resets, now: now), "Resets in 2h 15m")
    }

    func testRelativeUnder1Hour_OnlyMinutes() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let resets = date(addingHours: 0.5, to: now)
        XCTAssertEqual(ResetTimeFormatter.string(for: resets, now: now), "Resets in 30m")
    }

    func testRelativeWhenAlreadyPassed() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let past = date(addingHours: -1, to: now)
        XCTAssertEqual(ResetTimeFormatter.string(for: past, now: now), "Resets now")
    }

    func testMultiDay_IncludesDateAndRelative() {
        // ≥ 24h: show both absolute date and relative time.
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let resets = now.addingTimeInterval(2 * 86_400 + 3 * 3600 + 17 * 60)  // 2d 3h 17m
        let s = ResetTimeFormatter.string(for: resets, now: now)
        XCTAssertTrue(s.hasPrefix("Resets "), "Got: \(s)")
        XCTAssertTrue(s.contains("· in 2d 3h"), "Expected relative suffix: \(s)")
        // Verify absolute portion has the day-of-week comma format.
        XCTAssertTrue(s.contains(","), "Expected day-of-week comma: \(s)")
    }

    func testMultiDay_OnlyDays() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let resets = now.addingTimeInterval(5 * 86_400)  // exactly 5 days
        let s = ResetTimeFormatter.string(for: resets, now: now)
        XCTAssertTrue(s.contains("· in 5d"), "Got: \(s)")
    }

    func testMultiDay_MatchesClaudeCodeStatusBar() {
        // 6d 20h 13m → relative shown as "6d 20h"; date prefix included.
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let resets = now.addingTimeInterval(6 * 86_400 + 20 * 3600 + 13 * 60)
        let s = ResetTimeFormatter.string(for: resets, now: now)
        XCTAssertTrue(s.contains("· in 6d 20h"), "Got: \(s)")
    }
}
