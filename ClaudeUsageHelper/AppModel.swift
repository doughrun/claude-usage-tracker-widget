import Foundation
import Combine
import UsageCore

@MainActor
final class AppModel: ObservableObject {
    @Published var snapshot: UsageSnapshot?
    @Published var isPolling: Bool = false
}
