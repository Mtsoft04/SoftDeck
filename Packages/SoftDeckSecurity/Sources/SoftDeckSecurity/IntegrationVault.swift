import Foundation
import SoftDeckModels

public struct IntegrationVault: Sendable {
    private let storage: any SecureStorage

    public init(storage: any SecureStorage) {
        self.storage = storage
    }

    public func replace(_ value: String, id: CredentialID, origin: String) async throws {
        guard !value.isEmpty, value.utf8.count <= 4096,
              !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw IntegrationFailure.invalidCredential }
        try await storage.write(JSONEncoder().encode(Entry(origin: origin, value: value)), for: key(id))
    }

    public func resolve(_ id: CredentialID, origin: String) async throws -> String {
        guard let data = try await storage.read(key(id)),
              let entry = try? JSONDecoder().decode(Entry.self, from: data), entry.origin == origin
        else { throw IntegrationFailure.invalidCredential }
        return entry.value
    }

    public func remove(_ id: CredentialID) async throws {
        try await storage.remove(key(id))
    }

    private func key(_ id: CredentialID) -> SecureStorageKey {
        SecureStorageKey(service: "com.softmanh.softdeck.integrations", account: id.rawValue.uuidString)
    }

    private struct Entry: Codable {
        let origin: String
        let value: String
    }
}
