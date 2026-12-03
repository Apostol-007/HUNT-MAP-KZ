import Foundation

enum HuntNetworkPolicy {
    static let key = "hunt.network.strictOffline"
    static var offline: Bool { UserDefaults.standard.bool(forKey: key) }
    static func requireOnline() throws {
        if offline { throw URLError(.notConnectedToInternet) }
        try Task.checkCancellation()
    }
}
