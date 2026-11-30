import Foundation
import SoftDeckSecurity

public struct CloudKeyVault: Sendable {
    private let store: any SecureStorage

    public init(store: any SecureStorage = KeychainSecureStorage()) {
        self.store = store
    }

    public func save(_ value: CloudKey, workspace: UUID) async throws {
        try await store.write(Data(value.recoveryCode.utf8), for: identifier(workspace))
    }

    public func load(workspace: UUID) async throws -> CloudKey? {
        guard let data = try await store.read(identifier(workspace)),
              let code = String(data: data, encoding: .utf8) else { return nil }
        return try CloudKey(recoveryCode: code)
    }

    private func identifier(_ workspace: UUID) -> SecureStorageKey {
        SecureStorageKey(service: "com.softmanh.softdeck.cloud.workspace.v1", account: workspace.uuidString)
    }
}
