import CryptoKit
import Foundation
import SoftDeckModels

/// A flat envelope contains one manifest and an optional detached Ed25519 signature.
public enum PluginPackageVerifier {
    public static let maximumBytes = 64 * 1024
    public static let maximumManifestBytes = 40 * 1024

    private struct Envelope: Codable {
        let schema: Int
        let manifest: Data
        let signature: Signature?
    }

    private struct Signature: Codable {
        let algorithm: String
        let publicKey: Data
        let value: Data
    }

    public static func canonicalManifest(_ manifest: PluginManifest) throws -> Data {
        try manifest.validate()
        return try canonical(manifest)
    }

    public static func signedMessage(manifestBytes: Data, key: Data) -> Data {
        Data("SoftDeckPlugin:Ed25519:v1\u{0}".utf8) + key + manifestBytes
    }

    public static func fingerprint(_ rawKey: Data) throws -> String {
        guard rawKey.count == 32, (try? Curve25519.Signing.PublicKey(rawRepresentation: rawKey)) != nil else {
            throw PluginFailure.invalidSignature
        }
        return Data(SHA256.hash(data: rawKey)).map { String(format: "%02x", $0) }.joined()
    }

    public static func build(
        _ manifest: PluginManifest, publicKey: Data? = nil, signature: Data? = nil
    ) throws -> Data {
        let detached: Signature?
        switch (publicKey, signature) {
        case let (key?, value?):
            detached = Signature(algorithm: "Ed25519", publicKey: key, value: value)
        case (nil, nil): detached = nil
        default: throw PluginFailure.invalidSignature
        }
        let bytes = try canonical(Envelope(schema: 1, manifest: canonicalManifest(manifest), signature: detached))
        guard bytes.count <= maximumBytes else { throw PluginFailure.oversized }
        return bytes
    }

    public static func inspect(_ raw: Data, allowUnsigned: Bool) throws -> PluginRelease {
        guard raw.count <= maximumBytes else { throw PluginFailure.oversized }
        let envelope: Envelope = try decodeCanonical(raw)
        guard envelope.schema == 1, envelope.manifest.count <= maximumManifestBytes else {
            throw PluginFailure.invalidPackage
        }
        let manifest: PluginManifest = try decodeCanonical(envelope.manifest)
        try manifest.validate()
        guard !manifest.id.isReserved else { throw PluginFailure.identityConflict }
        guard let signature = envelope.signature else {
            guard allowUnsigned else { throw PluginFailure.unsignedDisabled }
            guard manifest.actions.allSatisfy({ $0.operation == .showMessage }), manifest.dependencies.isEmpty else {
                throw PluginFailure.permissionDenied
            }
            return PluginRelease(manifest: manifest, source: .localDeveloper, fingerprint: nil, package: raw)
        }
        let fingerprint = try verify(signature, manifest: envelope.manifest)
        return PluginRelease(manifest: manifest, source: .signed, fingerprint: fingerprint, package: raw)
    }

    private static func verify(_ signature: Signature, manifest: Data) throws -> String {
        let message = signedMessage(manifestBytes: manifest, key: signature.publicKey)
        guard signature.algorithm == "Ed25519", signature.publicKey.count == 32, signature.value.count == 64,
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: signature.publicKey),
              key.isValidSignature(signature.value, for: message)
        else { throw PluginFailure.invalidSignature }
        return try fingerprint(signature.publicKey)
    }

    private static func decodeCanonical<Value: Codable>(_ data: Data) throws -> Value {
        guard let value = try? JSONDecoder().decode(Value.self, from: data),
              let encoded = try? canonical(value), encoded == data else { throw PluginFailure.invalidPackage }
        return value
    }

    private static func canonical(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }
}
