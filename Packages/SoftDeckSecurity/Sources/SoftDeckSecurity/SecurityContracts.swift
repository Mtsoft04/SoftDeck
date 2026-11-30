import Foundation

public struct SecureStorageKey: Hashable, Sendable {
    public let service: String
    public let account: String

    public init(service: String, account: String) {
        self.service = service
        self.account = account
    }
}

public protocol SecureStorage: Sendable {
    func read(_ key: SecureStorageKey) async throws -> Data?
    func write(_ data: Data, for key: SecureStorageKey) async throws
    func remove(_ key: SecureStorageKey) async throws
}

public protocol PeerAuthenticator<Credential>: Sendable {
    associatedtype Credential: Sendable

    func authenticate(_ credential: Credential) async throws
}
