import Foundation

public enum UsageError: Error, Equatable {
    case cliMissing
    case notAuthenticated
    case notSubscriptionPlan
    case parseFailure(String)
    case subprocessFailure(Int32, String)
    case timeout
}
