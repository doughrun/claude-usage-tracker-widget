import Foundation

/// Parses the cleaned (ANSI-stripped) output of `claude /usage`.
///
/// Looks for the two bars we care about:
///   "Current session" / "XX% used" / "Resets <time>"
///   "Current week (all models)" / "YY% used" / "Resets <date+time>"
///
/// Also extracts the plan label from the welcome banner ("Claude Max", "Claude Pro").
public enum UsageOutputParser {

    public struct Parsed: Equatable {
        public let plan: String?
        public let session: UsageBar?
        public let weekly: UsageBar?
    }

    /// Header banner: "Opus 4.7 (1M context) · Claude Max" — we want the part after the dot.
    private static let planFromBanner = try! NSRegularExpression(
        pattern: #"·\s*(Claude\s+(?:Max|Pro|API))"#
    )

    /// Tolerates `25%used`, `25% used`, `25%  used` — some lines lose the
    /// space because the TUI inserts cursor-right escapes between them.
    private static let percentLine = try! NSRegularExpression(
        pattern: #"(\d{1,3})\s*%\s*used"#
    )

    /// Status-bar captures. The Claude Code TUI prints a status row near the
    /// top of every interactive session in the form:
    ///   "Session: 33.0% | Reset: 1hr 13m | Weekly: 3.0% | Weekly Reset: 6d 20hr 13m"
    /// This is fully self-contained — we get percentages AND reset times
    /// without ever sending `/usage`, which avoids hitting Anthropic's
    /// rate-limit on the underlying endpoint.
    private static let sessionPercentInBar = try! NSRegularExpression(
        pattern: #"Session:\s*([\d.]+)\s*%"#
    )
    private static let weeklyPercentInBar = try! NSRegularExpression(
        pattern: #"Weekly:\s*([\d.]+)\s*%"#
    )
    private static let sessionResetDuration = try! NSRegularExpression(
        pattern: #"(?<![\w])Reset:\s*([^|]+?)(?:\s*\||\n|$)"#
    )
    private static let weeklyResetDuration = try! NSRegularExpression(
        pattern: #"Weekly\s+Reset:\s*([^|]+?)(?:\s*\||\n|$)"#
    )
    /// Liberal `Resets …` capture for the WEEKLY line which is rendered
    /// cleanly. The session line gets a separate, even more permissive
    /// fallback below.
    private static let resetLine = try! NSRegularExpression(
        pattern: #"Resets?\s+([^\n]+?)(?:\s{2,}|\n|$)"#
    )
    /// Fallback for cursor-mangled session reset lines like
    /// "Rese s 5 m (Asia/Jerusalem)" — tolerates extra spaces
    /// inside "am"/"pm" and between digits.
    private static let timeOnlyLoose = try! NSRegularExpression(
        pattern: #"(\d{1,2})\s*([ap])\s*m\s*\(([^)]+)\)"#,
        options: [.caseInsensitive]
    )
    /// Fallback for cursor-mangled date+time like "Apr 24 at 12 a m (Asia/Jerusalem)".
    private static let dateAndTimeLoose = try! NSRegularExpression(
        pattern: #"([A-Z][a-z]{2})\s+(\d{1,2})\s+at\s+(\d{1,2})\s*([ap])\s*m\s*\(([^)]+)\)"#,
        options: [.caseInsensitive]
    )

    public static func parse(_ raw: String, now: Date = Date()) throws -> Parsed {
        let text = ANSI.strip(raw)

        // Detect the explicit "not subscription" guard rail.
        if text.range(of: "only available for subscription plans", options: .caseInsensitive) != nil {
            throw UsageError.notSubscriptionPlan
        }

        let plan = extractPlan(from: text)

        // The status bar at the top contains everything we need. We do NOT
        // send /usage anymore — Anthropic rate-limits that endpoint, and the
        // status bar is always present on every Claude Code startup.
        let session = extractFromStatusBar(weekly: false, in: text, now: now)
        let weekly = extractFromStatusBar(weekly: true, in: text, now: now)

        // Last-resort fallback: scrape the /usage panel if it ever rendered.
        // (If the helper still drives /usage for some reason, we'll use that.)
        let sessionFinal = session ?? extractBar(
            from: text,
            sectionHeading: "Current session",
            statusBarReset: nil,
            now: now
        )
        let weeklyFinal = weekly ?? extractBar(
            from: text,
            sectionHeading: "Current week (all models)",
            statusBarReset: nil,
            now: now
        )

        if sessionFinal == nil && weeklyFinal == nil {
            throw UsageError.parseFailure(
                "Could not find Session or Weekly fields in Claude Code status bar output"
            )
        }

        return Parsed(plan: plan, session: sessionFinal, weekly: weeklyFinal)
    }

    /// Parses both percentage and reset duration for one bar from the status
    /// row. Returns nil if either piece is missing.
    private static func extractFromStatusBar(weekly: Bool, in text: String, now: Date) -> UsageBar? {
        let percentRegex = weekly ? weeklyPercentInBar : sessionPercentInBar
        let resetRegex = weekly ? weeklyResetDuration : sessionResetDuration
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        guard let pm = percentRegex.firstMatch(in: text, range: fullRange),
              pm.numberOfRanges >= 2,
              let pct = Double(nsText.substring(with: pm.range(at: 1)))
        else { return nil }

        guard let rm = resetRegex.firstMatch(in: text, range: fullRange),
              rm.numberOfRanges >= 2
        else { return nil }
        let durationText = nsText.substring(with: rm.range(at: 1)).trimmingCharacters(in: .whitespaces)
        guard let seconds = DurationParser.parse(durationText) else { return nil }

        return UsageBar(
            percent: pct / 100.0,
            resetsAt: now.addingTimeInterval(seconds)
        )
    }

    /// Pulls "Reset: 1hr 53m" or "Weekly Reset: 6d 20hr 53m" from the status bar.
    private static func extractStatusBarReset(weekly: Bool, in text: String, now: Date) -> Date? {
        let regex = weekly ? weeklyResetDuration : sessionResetDuration
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        guard let m = regex.firstMatch(in: text, range: fullRange),
              m.numberOfRanges >= 2
        else { return nil }
        let raw = nsText.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
        guard let seconds = DurationParser.parse(raw) else { return nil }
        return now.addingTimeInterval(seconds)
    }

    private static func extractPlan(from text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = planFromBanner.firstMatch(in: text, range: range),
              match.numberOfRanges >= 2,
              let r = Range(match.range(at: 1), in: text)
        else { return nil }
        // Collapse internal whitespace ("Claude  Max" → "Claude Max").
        return String(text[r])
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Extracts a bar by finding its heading, then grabbing the next "% used"
    /// line. Reset time comes preferentially from the status bar (clean) and
    /// falls back to scraping the panel.
    private static func extractBar(
        from text: String,
        sectionHeading: String,
        statusBarReset: Date?,
        now: Date
    ) -> UsageBar? {
        guard let headingRange = text.range(of: sectionHeading) else { return nil }

        // Section body is from heading end to the next section's heading (or
        // end of relevant output). Real `/usage` output uses single newlines
        // between rows, so we can't rely on `\n\n` boundaries — instead, stop
        // at the next "Current ", "What's contributing", or "Extra usage"
        // heading.
        let searchRange = headingRange.upperBound..<text.endIndex
        let body = text[searchRange]

        let stopMarkers = ["Current ", "What's contributing", "Extra usage"]
        let bodyEnd: String.Index = {
            var earliest: String.Index?
            for marker in stopMarkers {
                if let r = body.range(of: marker), earliest == nil || r.lowerBound < earliest! {
                    earliest = r.lowerBound
                }
            }
            return earliest ?? body.endIndex
        }()
        let section = String(body[..<bodyEnd])

        guard let percent = firstPercent(in: section) else { return nil }

        // Reset time strategy, in priority order:
        //   1. The status bar duration (cleanest — no cursor games).
        //   2. Strict `Resets <text>` from the panel parsed by ResetTimeParser.
        //   3. Loose date+time / time-only fallback in case both above miss.
        let resetsAt: Date? = statusBarReset
            ?? firstResetTime(in: section).flatMap { ResetTimeParser.parse($0, now: now) }
            ?? looseResetTime(in: section, now: now)

        guard let resetsAt else { return nil }
        return UsageBar(percent: Double(percent) / 100.0, resetsAt: resetsAt)
    }

    /// Last-resort reset-time finder. Looks for a fully-spelled date+time first
    /// (weekly bars never get cursor-mangled), then a loose time-only pattern
    /// for the session bar. Reconstructs canonical form before passing back to
    /// ResetTimeParser.
    private static func looseResetTime(in text: String, now: Date) -> Date? {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        if let m = dateAndTimeLoose.firstMatch(in: text, range: fullRange),
           m.numberOfRanges == 6 {
            let mon = nsText.substring(with: m.range(at: 1))
            let day = nsText.substring(with: m.range(at: 2))
            let hour = nsText.substring(with: m.range(at: 3))
            let ap = nsText.substring(with: m.range(at: 4))
            let tz = nsText.substring(with: m.range(at: 5))
            let canonical = "\(mon) \(day) at \(hour)\(ap.lowercased())m (\(tz))"
            if let d = ResetTimeParser.parse(canonical, now: now) { return d }
        }

        if let m = timeOnlyLoose.firstMatch(in: text, range: fullRange),
           m.numberOfRanges == 4 {
            let hour = nsText.substring(with: m.range(at: 1))
            let ap = nsText.substring(with: m.range(at: 2))
            let tz = nsText.substring(with: m.range(at: 3))
            let canonical = "\(hour)\(ap.lowercased())m (\(tz))"
            if let d = ResetTimeParser.parse(canonical, now: now) { return d }
        }

        return nil
    }

    private static func firstPercent(in text: String) -> Int? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = percentLine.firstMatch(in: text, range: range),
              match.numberOfRanges >= 2,
              let r = Range(match.range(at: 1), in: text),
              let value = Int(text[r])
        else { return nil }
        return value
    }

    private static func firstResetTime(in text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = resetLine.firstMatch(in: text, range: range),
              match.numberOfRanges >= 2,
              let r = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[r]).trimmingCharacters(in: .whitespaces)
    }
}
