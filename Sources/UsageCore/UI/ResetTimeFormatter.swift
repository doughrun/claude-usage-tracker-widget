import Foundation

/// Renders a reset `Date` for display under a usage bar.
///
///   < 24h:  "Resets in 2h 14m"                    (relative only — same day)
///   ≥ 24h:  "Resets Mon, Apr 21 · in 6d 20h"      (date + relative for context)
public enum ResetTimeFormatter {

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f
    }()

    public static func string(for resetsAt: Date, now: Date = Date()) -> String {
        let interval = resetsAt.timeIntervalSince(now)
        if interval <= 0 {
            return "Resets now"
        }
        let relative = humanize(seconds: interval)
        if interval < 24 * 60 * 60 {
            return "Resets in \(relative)"
        }
        return "Resets \(dateFormatter.string(from: resetsAt)) · in \(relative)"
    }

    private static func humanize(seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let days = total / 86_400
        let hours = (total % 86_400) / 3600
        let minutes = (total % 3600) / 60

        if days > 0 {
            // For multi-day spans, minutes are noise — drop them.
            if hours == 0 { return "\(days)d" }
            return "\(days)d \(hours)h"
        }
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}
