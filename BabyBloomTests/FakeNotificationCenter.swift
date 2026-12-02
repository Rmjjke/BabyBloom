import UserNotifications
@testable import BabyBloom

/// Holds requests as the system centre would: an add under a pending id
/// replaces it.
final class FakeNotificationCenter: NotificationCenterSeam, @unchecked Sendable {
    private let lock = NSLock()
    private var store: [String: UNNotificationRequest] = [:]

    var requests: [String: UNNotificationRequest] { lock.withLock { store } }

    func pending() async -> [UNNotificationRequest] { lock.withLock { Array(store.values) } }

    func add(_ request: UNNotificationRequest, then: (@Sendable () -> Void)?) {
        lock.withLock { store[request.identifier] = request }
        then?()
    }

    func remove(_ identifiers: [String]) {
        lock.withLock { identifiers.forEach { store[$0] = nil } }
    }
}
