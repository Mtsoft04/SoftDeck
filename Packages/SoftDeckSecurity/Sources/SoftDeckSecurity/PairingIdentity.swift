import CryptoKit
import Foundation
import Security
import SoftDeckModels

public enum PairingError: String, Error, Sendable {
    case invalidEndpoint, networkUnavailable, localNetworkUnavailable, discoveryFailed
    case connectionFailed, timeout, tlsVerificationFailed, protocolMismatch, invalidMessage
    case invalidInvitation, expiredInvitation, verificationMismatch, identityConflict
    case rejected, expired, rateLimited, trustPersistenceFailed, keychainUnavailable, revoked, cancelled
    case tlsIdentityUnavailable, cameraUnavailable
}

public struct PairingPeer: Codable, Equatable, Sendable, Identifiable {
    public let id: DeviceID
    public let name: String
    public let platform: DevicePlatform
    public let applicationVersion: String
    public let keyVersion: UInt16
    public let publicKey: Data

    public var fingerprint: Data {
        Data(SHA256.hash(data: publicKey))
    }

    public func validate(platform expected: DevicePlatform? = nil) throws {
        let versionCharacters = Set("0123456789.")
        guard keyVersion == 1, (1 ... 48).contains(applicationVersion.utf8.count),
              applicationVersion.allSatisfy(versionCharacters.contains),
              expected == nil || expected == platform, !name.isEmpty, name.utf8.count <= 120,
              name.utf8.elementsEqual(name.precomposedStringWithCanonicalMapping.utf8),
              !name.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0) || $0.properties.generalCategory == .format
              }), publicKey.count == 65
        else { throw PairingError.invalidMessage }
        do {
            _ = try P256.Signing.PublicKey(x963Representation: publicKey)
        } catch { throw PairingError.invalidMessage }
    }

    public func verify(_ signature: Data, message: Data) throws {
        guard signature.count == 64 else { throw PairingError.verificationMismatch }
        let key = try P256.Signing.PublicKey(x963Representation: publicKey)
        let proof = try P256.Signing.ECDSASignature(rawRepresentation: signature)
        guard key.isValidSignature(proof, for: message) else { throw PairingError.verificationMismatch }
    }

    public func validateDesktopAgent() throws {
        guard platform == .macOS || platform == .windows else { throw PairingError.invalidMessage }
        try validate()
    }

    public func validateMobileController() throws {
        guard platform == .iOS || platform == .android else { throw PairingError.invalidMessage }
        try validate()
    }
}

public struct LocalPairingIdentity: Sendable {
    public let peer: PairingPeer
    public let createdAt: Date
    fileprivate let privateKey: P256.Signing.PrivateKey

    public func sign(_ bytes: Data) throws -> Data {
        try privateKey.signature(for: bytes).rawRepresentation
    }
}

public actor PairingIdentityStore {
    private struct Record: Codable {
        let version: Int
        let id: DeviceID
        let createdAt: Date
        let privateKey: Data
    }

    private let storage: any SecureStorage
    private let key: SecureStorageKey
    private var loading = false

    public init(storage: any SecureStorage, namespace: String) {
        self.storage = storage
        key = SecureStorageKey(service: namespace, account: "pairing-identity-v1")
    }

    /// `hasExistingTrust` prevents silently replacing a missing local key after pairing.
    public func load(
        name: String, platform: DevicePlatform, appVersion: String = "0", preferredID: DeviceID? = nil,
        hasExistingTrust: Bool
    ) async throws -> LocalPairingIdentity {
        guard !loading else { throw PairingError.keychainUnavailable }
        loading = true
        defer { loading = false }
        do {
            if let encoded = try await storage.read(key) {
                try Task.checkCancellation()
                guard encoded.count <= 4096 else { throw PairingError.keychainUnavailable }
                let record = try JSONDecoder().decode(Record.self, from: encoded)
                guard record.version == 1, preferredID == nil || preferredID == record.id else {
                    throw PairingError.identityConflict
                }
                return try identity(record: record, name: name, platform: platform, version: appVersion)
            }
            guard !hasExistingTrust else { throw PairingError.keychainUnavailable }
            let keyMaterial = P256.Signing.PrivateKey()
            let record = Record(version: 1, id: preferredID ?? DeviceID(), createdAt: Date(),
                                privateKey: keyMaterial.rawRepresentation)
            let result = try identity(record: record, name: name, platform: platform, version: appVersion)
            try await storage.write(JSONEncoder().encode(record), for: key)
            return result
        } catch let failure as PairingError {
            throw failure
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PairingError.keychainUnavailable
        }
    }

    private func identity(
        record: Record, name: String, platform: DevicePlatform, version: String
    ) throws -> LocalPairingIdentity {
        let key = try P256.Signing.PrivateKey(rawRepresentation: record.privateKey)
        let peer = PairingPeer(id: record.id, name: name.precomposedStringWithCanonicalMapping,
                               platform: platform, applicationVersion: version, keyVersion: 1,
                               publicKey: key.publicKey.x963Representation)
        try peer.validate()
        return LocalPairingIdentity(peer: peer, createdAt: record.createdAt, privateKey: key)
    }
}

public enum PairingRandom {
    public static func nonce() throws -> Data {
        var bytes = [UInt8](repeating: 0, count: 32)
        let result = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard result == errSecSuccess else { throw PairingError.keychainUnavailable }
        return Data(bytes)
    }
}
