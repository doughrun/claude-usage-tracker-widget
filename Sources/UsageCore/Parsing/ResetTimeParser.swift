import Foundation

/// Parses reset-time strings as printed by `claude /usage`. Two known formats:
///   "5am (Asia/Jerusalem)"                  — same-day or next-day occurrence of that hour
///   "Apr 24 at 12am (Asia/Jerusalem)"       — absolute date + time
///
/// All times are wall-clock in the named timezone. We resolve them to a `Date`
/// by treating the string as authoritative and converting via the named TZ.
enum ResetTimeParser {

    /// "5am (Asia/Jerusalem)" or "12pm (UTC)"
    private static let timeOnly = try! NSRegularExpression(
        pattern: #"^\s*(\d{1,2})(am|pm)\s*\(([^)]+)\)\s*$"#,
        options: [.caseInsensitive]
    )

    /// "Apr 24 at 12am (Asia/Jerusalem)"
    private static let dateAndTime = try! NSRegularExpression(
        pattern: #"^\s*([A-Z][a-z]{2})\s+(\d{1,2})\s+at\s+(\d{1,2})(am|pm)\s*\(([^)]+)\)\s*$"#,
        options: [.caseInsensitive]
    )

    /// Parses against `now` so "5am" can be resolved to today vs. tomorrow.
    /// Returns nil if the string doesn't match either format.
    static func parse(_ raw: String, now: Date = Date()) -> Date? {
        if let date = parseTimeOnly(raw, now: now) { return date }
        if let date = parseDateAndTime(raw, now: now) { return date }
        return nil
    }

    private static func parseTimeOnly(_ raw: String, now: Date) -> Date? {
        let range = NSRange(raw.startIndex..., in: raw)
        guard let match = timeOnly.firstMatch(in: raw, range: range),
              match.numberOfRanges == 4,
              let hourRange = Range(match.range(at: 1), in: raw),
              let ampmRange = Range(match.range(at: 2), in: raw),
              let tzRange = Range(match.range(at: 3), in: raw),
              let hour12 = Int(raw[hourRange]),
              let tz = TimeZone(identifier: String(raw[tzRange]))
        else { return nil }

        let ampm = raw[ampmRange].lowercased()
        let hour24 = to24Hour(hour12: hour12, ampm: ampm)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz

        var comps = cal.dateComponents([.year, .month, .day], from: now)
        comps.hour = hour24
        comps.minute = 0
        comps.second = 0

        guard var candidate = cal.date(from: comps) else { return nil }
        if candidate <= now {
            // Reset time has already passed today — it's tomorrow's occurrence.
            candidate = cal.date(byAdding: .day, value: 1, to: candidate) ?? candidate
        }
        return candidate
    }

    private static func parseDateAndTime(_ raw: String, now: Date) -> Date? {
        let range = NSRange(raw.startIndex..., in: raw)
        guard let match = dateAndTime.firstMatch(in: raw, range: range),
              match.numberOfRanges == 6,
              let monRange = Range(match.range(at: 1), in: raw),
              let dayRange = Range(match.range(at: 2), in: raw),
              let hourRange = Range(match.range(at: 3), in: raw),
              let ampmRange = Range(match.range(at: 4), in: raw),
              let tzRange = Range(match.range(at: 5), in: raw),
              let day = Int(raw[dayRange]),
              let hour12 = Int(raw[hourRange]),
              let tz = TimeZone(identifier: String(raw[tzRange])),
              let month = monthNumber(String(raw[monRange]))
        else { return nil }

        let ampm = raw[ampmRange].lowercased()
        let hour24 = to24Hour(hour12: hour12, ampm: ampm)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz

        // Pick the year that makes the date land in the future relative to `now`,
        // because `/usage` never includes the year.
        let nowYear = cal.component(.year, from: now)
        for yearCandidate in [nowYear, nowYear + 1] {
            var comps = DateComponents()
            comps.year = yearCandidate
            comps.month = month
            comps.day = day
            comps.hour = hour24
            comps.minute = 0
            comps.second = 0
            if let date = cal.date(from: comps), date > now {
                return date
            }
        }
        return nil
    }

    private static func to24Hour(hour12: Int, ampm: String) -> Int {
        let h = hour12 % 12
        return ampm == "pm" ? h + 12 : h
    }

    private static let monthMap: [String: Int] = [
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
        "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
    ]

    private static func monthNumber(_ s: String) -> Int? {
        monthMap[s.lowercased()]
    }
}
