import Foundation

/// Shared identifier used by both the helper app and the widget extension to
/// access the same App Group container. Keep in sync with the entitlements
/// files in ClaudeUsageHelper/ and ClaudeUsageWidget/.
public enum AppGroup {
    public static let identifier = "group.com.doranyakovi.claudeusage"
}
