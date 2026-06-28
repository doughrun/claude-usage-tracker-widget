import Foundation

/// Parses human duration strings as printed by Claude Code's status bar:
///   "1hr 53m"
///   "6d 20hr 53m"
///   "47m"
///   "2h 14m"
///
/// Returns the duration in seconds. Returns nil if the string contains no
/// recognizable units.
enum DurationParser {

    /// Captures `<number><unit>` pairs where unit is one of d, h, hr, m, min, s, sec.
    private static let pair = try! NSRegularExpression(
        pattern: #"(\d+)\s*(d(?:ays?)?|hr?|hours?|m(?:in)?(?:utes?)?|s(?:ec)?(?:onds?)?)"#,
        options: [.caseInsensitive]
    )

    static func parse(_ raw: String) -> TimeInterval? {
        let nsRaw = raw as NSString
        let matches = pair.matches(in: raw, range: NSRange(location: 0, length: nsRaw.length))
        guard !matches.isEmpty else { return nil }

        var total: TimeInterval = 0
        for m in matches {
            guard m.numberOfRanges == 3,
                  let value = Double(nsRaw.substring(with: m.range(at: 1)))
            else { continue }
            let unit = nsRaw.substring(with: m.range(at: 2)).lowercased()
            total += value * unitSeconds(unit)
        }
        return total > 0 ? total : nil
    }

    private static func unitSeconds(_ unit: String) -> TimeInterval {
        switch unit {
        case "d", "day", "days":                                           return 86_400
        case "h", "hr", "hour", "hours":                                   return 3_600
        case "m", "min", "mins", "minute", "minutes":                      return 60
        case "s", "sec", "secs", "second", "seconds":                      return 1
        default:                                                           return 0
        }
    }
}
