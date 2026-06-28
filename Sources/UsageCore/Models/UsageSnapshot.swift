import Foundation

/// One read of `/usage`. Either contains valid bars (`.ok`) or an error state.
public struct UsageSnapshot: Codable, Equatable, Sendable {
    public let state: UsageState
    public let plan: String?            // e.g. "Claude Max", "Claude Pro"
    public let session: UsageBar?
    public let weekly: UsageBar?
    public let fetchedAt: Date

    public init(
        state: UsageState,
        plan: String?,
        session: UsageBar?,
        weekly: UsageBar?,
        fetchedAt: Date
    ) {
        self.state = state
        self.plan = plan
        self.session = session
        self.weekly = weekly
        self.fetchedAt = fetchedAt
    }
}

public enum UsageState: String, Codable, Sendable {
    case ok
    case cliMissing
    case notAuthenticated
    case notSubscriptionPlan
    case parseFailure
    case subprocessFailure
}

public struct UsageBar: Codable, Equatable, Sendable {
    public let percent: Double          // 0.0 ... 1.0
    public let resetsAt: Date

    public init(percent: Double, resetsAt: Date) {
        self.percent = max(0.0, min(1.0, percent))
        self.resetsAt = resetsAt
    }
}
