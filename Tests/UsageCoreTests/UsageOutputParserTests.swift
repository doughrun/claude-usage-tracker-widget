import XCTest
@testable import UsageCore

final class UsageOutputParserTests: XCTestCase {

    /// The actual ANSI-stripped output captured during Phase 0 verification on
    /// the user's Claude Max account. This is the ground truth our parser
    /// MUST handle correctly.
    private let realOutput = """
    Claude Code v2.1.112
    Opus 4.7 (1M context) · Claude Max
    /Users/doranyakovi

    Current session
    ████▌                                              12% used
    Resets 5am (Asia/Jerusalem)

    Current week (all models)
    ▌                                                  1% used
    Resets Apr 24 at 12am (Asia/Jerusalem)

    Current week (Sonnet only)
                                                       0% used
    Resets Apr 24 at 1am (Asia/Jerusalem)
    """

    private func date(year: Int, month: Int, day: Int, hour: Int, tz: String = "Asia/Jerusalem") -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: tz)!
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testParsesRealOutput() throws {
        let now = date(year: 2026, month: 4, day: 17, hour: 3)
        let parsed = try UsageOutputParser.parse(realOutput, now: now)

        XCTAssertEqual(parsed.plan, "Claude Max")

        XCTAssertNotNil(parsed.session)
        XCTAssertEqual(parsed.session?.percent ?? 0, 0.12, accuracy: 0.001)
        XCTAssertEqual(parsed.session?.resetsAt, date(year: 2026, month: 4, day: 17, hour: 5))

        XCTAssertNotNil(parsed.weekly)
        XCTAssertEqual(parsed.weekly?.percent ?? 0, 0.01, accuracy: 0.001)
        XCTAssertEqual(parsed.weekly?.resetsAt, date(year: 2026, month: 4, day: 24, hour: 0))
    }

    func testNotSubscriptionPlan_ThrowsTypedError() {
        let output = """
        Sonnet 4.6 · Claude API · doran's Organization
        /usage is only available for subscription plans.
        """
        XCTAssertThrowsError(try UsageOutputParser.parse(output)) { error in
            XCTAssertEqual(error as? UsageError, .notSubscriptionPlan)
        }
    }

    func testGarbageOutput_ThrowsParseFailure() {
        XCTAssertThrowsError(try UsageOutputParser.parse("hello world")) { error in
            if case .parseFailure = error as? UsageError { return }
            XCTFail("Expected parseFailure, got \(error)")
        }
    }

    func testHandlesAnsiEscapeSequences() throws {
        let withANSI = "\u{1B}[1mCurrent session\u{1B}[0m\n████▌  12% used\nResets 5am (Asia/Jerusalem)\n\n"
            + "\u{1B}[1mCurrent week (all models)\u{1B}[0m\n▌  1% used\nResets Apr 24 at 12am (Asia/Jerusalem)\n"
        let now = date(year: 2026, month: 4, day: 17, hour: 3)
        let parsed = try UsageOutputParser.parse(withANSI, now: now)
        XCTAssertEqual(parsed.session?.percent ?? 0, 0.12, accuracy: 0.001)
        XCTAssertEqual(parsed.weekly?.percent ?? 0, 0.01, accuracy: 0.001)
    }

    func testIgnoresSonnetOnlyBar() throws {
        // The "Current week (Sonnet only)" section must NOT clobber the all-models bar.
        let now = date(year: 2026, month: 4, day: 17, hour: 3)
        let parsed = try UsageOutputParser.parse(realOutput, now: now)
        XCTAssertEqual(parsed.weekly?.percent ?? -1, 0.01, accuracy: 0.001) // not 0%
    }

    /// Real output captured from the helper running on the user's machine.
    /// The /usage panel mangles the session-reset text via cursor-position
    /// escapes ("Rese[1Cs[1C5[1Cm" — missing letters were drawn elsewhere).
    /// We rely on the status bar at the top for the session reset duration
    /// because it's rendered cleanly. Percentages still come from the panel.
    func testRealCapturedOutput() throws {
        // Includes the clean status bar AND the cursor-mangled /usage panel —
        // matches what the helper actually captures in production.
        let raw = """
        \u{1B}[38;5;26mcwd: / | Model: Opus 4.7 (1M context) | Session: 22.0%\u{1B}[38;5;246m | \u{1B}[38;5;111mReset: 1hr 53m\u{1B}[38;5;246m | \u{1B}[38;5;111mWeekly: 2.0%\u{1B}[38;5;246m | \u{1B}[38;5;111mWeekly Reset: 6d 20hr 53m\u{1B}[38;5;246m | \u{1B}[38;5;70mCost: $0.00\u{1B}[39m

        \u{1B}[2C\u{1B}[1mCurrent session\u{1B}[22m
        \u{1B}[2C\u{1B}[1B\u{1B}[48;5;102m\u{1B}[38;5;153m████████████▌                                     \u{1B}[1C\u{1B}[39m\u{1B}[49m25%\u{1B}[1Cused
        \u{1B}[2C\u{1B}[1B\u{1B}[38;5;246mRese\u{1B}[1Cs\u{1B}[1C5\u{1B}[1Cm (Asia/Jerusalem)
        \u{1B}[2C\u{1B}[2B\u{1B}[39m\u{1B}[1mCurrent week (all models)
        \u{1B}[2C\u{1B}[1B\u{1B}[22m\u{1B}[48;5;102m\u{1B}[38;5;153m█                                                 \u{1B}[1C\u{1B}[39m\u{1B}[49m2%\u{1B}[1Cused
        \u{1B}[2C\u{1B}[1B\u{1B}[38;5;246mResets Apr 24 at 12am (Asia/Jerusalem)
        """
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let parsed = try UsageOutputParser.parse(raw, now: now)

        // Everything now comes from the status bar — slightly different from
        // the /usage panel (which would show 25%/2%) because the status bar
        // is computed at startup. This is preferred: it avoids hitting the
        // rate-limited /usage endpoint.
        XCTAssertEqual(parsed.session?.percent ?? -1, 0.22, accuracy: 0.001)
        XCTAssertEqual(parsed.weekly?.percent ?? -1, 0.02, accuracy: 0.001)

        // Reset times come from the status bar durations: now + 1h 53m and now + 6d 20h 53m.
        let expectedSession = now.addingTimeInterval(1 * 3600 + 53 * 60)
        let expectedWeekly = now.addingTimeInterval(6 * 86_400 + 20 * 3600 + 53 * 60)
        XCTAssertEqual(parsed.session?.resetsAt, expectedSession)
        XCTAssertEqual(parsed.weekly?.resetsAt, expectedWeekly)
    }

    /// Even when Anthropic rate-limits the /usage endpoint and the panel
    /// shows "Failed to load usage data", the status bar still has the data
    /// we need. The parser must NOT throw parseFailure in this case.
    func testStatusBarOnly_RateLimitedUsagePanel() throws {
        let raw = """
        \u{1B}[38;5;26mcwd: / | Model: Opus 4.7 (1M context) | Session: 33.0%\u{1B}[38;5;246m | \u{1B}[38;5;111mReset: 1hr 13m\u{1B}[38;5;246m | \u{1B}[38;5;111mWeekly: 3.0%\u{1B}[38;5;246m | \u{1B}[38;5;111mWeekly Reset: 6d 20hr 13m\u{1B}[38;5;246m | \u{1B}[38;5;70mCost: $0.00\u{1B}[39m

        \u{1B}[2C\u{1B}[30A\u{1B}[38;5;211mError: Failed to load usage data: {"error":{"type":"rate_limit_error","message":"Rate limited. Please try again later."}}
        """
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let parsed = try UsageOutputParser.parse(raw, now: now)

        XCTAssertEqual(parsed.session?.percent ?? -1, 0.33, accuracy: 0.001)
        XCTAssertEqual(parsed.weekly?.percent ?? -1, 0.03, accuracy: 0.001)
        XCTAssertEqual(parsed.session?.resetsAt, now.addingTimeInterval(1 * 3600 + 13 * 60))
        XCTAssertEqual(parsed.weekly?.resetsAt, now.addingTimeInterval(6 * 86_400 + 20 * 3600 + 13 * 60))
    }
}
