import Foundation

/// Reads and writes the most recent `UsageSnapshot` to a JSON file inside the
/// shared App Group container. Both helper and widget use this same file.
public struct SharedStorage {

    public enum StorageError: Error {
        case appGroupContainerUnavailable
    }

    private let containerURL: URL
    private let fileURL: URL

    public init(appGroup: String = AppGroup.identifier) throws {
        guard let url = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
        ) else {
            throw StorageError.appGroupContainerUnavailable
        }
        self.containerURL = url
        self.fileURL = url.appendingPathComponent("snapshot.json")
    }

    public func read() -> UsageSnapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(UsageSnapshot.self, from: data)
    }

    public func write(_ snapshot: UsageSnapshot) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snapshot)
        // Atomic write so the widget never reads a half-written file.
        try data.write(to: fileURL, options: [.atomic])
    }

    /// Path to a debug file capturing the last raw `/usage` output. Helpful
    /// when the parser fails — the user can open this file to see exactly
    /// what the TUI produced.
    public var debugLogURL: URL {
        containerURL.appendingPathComponent("last-output.txt")
    }

    public func writeDebugLog(_ contents: String) {
        try? contents.write(to: debugLogURL, atomically: true, encoding: .utf8)
    }
}
