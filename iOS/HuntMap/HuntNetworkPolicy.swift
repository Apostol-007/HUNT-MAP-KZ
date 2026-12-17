import Foundation

enum HuntNetworkPolicy {
    static let key = "hunt.network.strictOffline"
    static var offline: Bool { UserDefaults.standard.bool(forKey: key) }
    private static let registry = SessionRegistry()
    static var blockedRequests: Int { registry.blockedCount }
    static var cancelledSessions: Int { registry.cancelledCount }

    static func requireOnline() throws {
        if offline { registry.recordBlocked(); throw URLError(.notConnectedToInternet) }
        try Task.checkCancellation()
    }

    static func session(delegate: URLSessionDelegate? = nil) throws -> URLSession {
        try registry.create(delegate: delegate)
    }

    static func finish(_ session: URLSession) {
        registry.remove(session)
        session.finishTasksAndInvalidate()
    }

    static func cancelExternalRequests() {
        registry.cancelAll()
    }

    static func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let connection = try session()
        defer { finish(connection) }
        let result = try await connection.data(for: request)
        try requireOnline()
        return result
    }

    static func data(from url: URL) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url))
    }

    static func download(for request: URLRequest) async throws -> (URL, URLResponse) {
        let connection = try session()
        defer { finish(connection) }
        let result = try await connection.download(for: request)
        do { try requireOnline() }
        catch { try? FileManager.default.removeItem(at: result.0); throw error }
        return result
    }

    static func download(from url: URL) async throws -> (URL, URLResponse) {
        try await download(for: URLRequest(url: url))
    }

    private final class SessionRegistry: @unchecked Sendable {
        private let lock = NSLock()
        private var sessions: [ObjectIdentifier: URLSession] = [:]
        private var blocked = 0
        private var cancelled = 0
        var blockedCount: Int { lock.lock(); defer { lock.unlock() }; return blocked }
        var cancelledCount: Int { lock.lock(); defer { lock.unlock() }; return cancelled }
        func recordBlocked() { lock.lock(); blocked += 1; lock.unlock() }

        func create(delegate: URLSessionDelegate?) throws -> URLSession {
            lock.lock()
            defer { lock.unlock() }
            if HuntNetworkPolicy.offline { blocked += 1; throw URLError(.notConnectedToInternet) }
            try Task.checkCancellation()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.waitsForConnectivity = false
            let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
            sessions[ObjectIdentifier(session)] = session
            return session
        }

        func remove(_ session: URLSession) {
            lock.lock()
            sessions.removeValue(forKey: ObjectIdentifier(session))
            lock.unlock()
        }

        func cancelAll() {
            lock.lock()
            let active = Array(sessions.values)
            cancelled += active.count
            sessions.removeAll()
            lock.unlock()
            for session in active { session.invalidateAndCancel() }
        }
    }
}
