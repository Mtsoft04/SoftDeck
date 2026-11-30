import CryptoKit
import Foundation

public enum CloudFailure: String, Error, Sendable, Equatable {
    case invalidConfiguration, unauthenticated, denied, unavailable, malformed, tooLarge
    case invalidKey, wrongWorkspace, integrityFailure, conflict, pending, busy
}

public struct CloudKey: Sendable {
    private let bytes: Data

    public init(recoveryCode: String) throws {
        let content = recoveryCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard content.utf8.count == 44, let bytes = Data(base64Encoded: content),
              bytes.count == 32, bytes.base64EncodedString() == content else { throw CloudFailure.invalidKey }
        self.bytes = bytes
    }

    public static func generate() -> Self {
        Self(bytes: SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    private init(bytes: Data) {
        self.bytes = bytes
    }

    public var recoveryCode: String {
        bytes.base64EncodedString()
    }

    fileprivate func key(for purpose: CloudPurpose) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: bytes),
                               info: Data("SoftDeck.Cloud.v1.\(purpose.rawValue)".utf8), outputByteCount: 32)
    }
}

public enum CloudPurpose: String, Codable, Sendable {
    case backup, configuration
}

public struct EncryptedWorkspace: Codable, Equatable, Sendable {
    public static let maximumPayload = 2 * 1024 * 1024
    public static let maximumFile = 3 * 1024 * 1024
    public let schema: Int
    public let keyVersion: Int
    public let workspace: UUID
    public let transaction: UUID
    public let revision: Int64
    public let purpose: CloudPurpose
    public let ciphertext: Data

    public static func seal(
        _ data: Data, key: CloudKey, workspace: UUID, transaction: UUID = UUID(),
        revision: Int64 = 0, purpose: CloudPurpose
    ) throws -> Self {
        guard data.count <= maximumPayload, revision >= 0 else { throw CloudFailure.tooLarge }
        let associated = associatedData(workspace, transaction, revision, purpose)
        let sealed = try AES.GCM.seal(data, using: key.key(for: purpose), authenticating: associated)
        guard let bytes = sealed.combined else { throw CloudFailure.integrityFailure }
        return Self(schema: 1, keyVersion: 1, workspace: workspace, transaction: transaction,
                    revision: revision, purpose: purpose, ciphertext: bytes)
    }

    public func open(key: CloudKey, workspace expected: UUID, purpose expectedPurpose: CloudPurpose) throws -> Data {
        guard workspace == expected, purpose == expectedPurpose else { throw CloudFailure.wrongWorkspace }
        try validate()
        do {
            let box = try AES.GCM.SealedBox(combined: ciphertext)
            return try AES.GCM.open(box, using: key.key(for: purpose),
                                    authenticating: Self.associatedData(workspace, transaction, revision, purpose))
        } catch { throw CloudFailure.integrityFailure }
    }

    public func encoded() throws -> Data {
        try validate()
        return try JSONEncoder().encode(self)
    }

    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= maximumFile else { throw CloudFailure.tooLarge }
        let envelope = try JSONDecoder().decode(Self.self, from: bytes)
        try envelope.validate()
        return envelope
    }

    public func validate() throws {
        guard schema == 1, keyVersion == 1, revision >= 0 else { throw CloudFailure.malformed }
        guard (28 ... Self.maximumPayload + 28).contains(ciphertext.count) else { throw CloudFailure.tooLarge }
    }

    private static func associatedData(
        _ workspace: UUID, _ transaction: UUID, _ revision: Int64, _ purpose: CloudPurpose
    ) -> Data {
        Data("SoftDeck|1|1|\(workspace.uuidString)|\(transaction.uuidString)|\(revision)|\(purpose.rawValue)".utf8)
    }
}
