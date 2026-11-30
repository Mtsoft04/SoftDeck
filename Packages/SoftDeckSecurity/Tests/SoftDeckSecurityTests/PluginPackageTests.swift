import CryptoKit
import Foundation
import SoftDeckModels
@testable import SoftDeckSecurity
import Testing

private func noteManifest(
    title: String = "Example Note", id: String = "com.example.note"
) throws -> PluginManifest {
    try PluginManifest(
        id: PluginKey(id), version: PluginVersion("1.0.0"), name: title, summary: "Display a message.",
        publisher: "Example", category: .productivity, minimumHost: PluginVersion("0.0.0"),
        platforms: [.iOS], permissions: [.display],
        actions: [.init(id: "show", name: "Show note", operation: .showMessage, message: "Hello")]
    )
}

@Test func signedPluginBindsPublisherAndExactManifestBytes() throws {
    let manifest = try noteManifest()
    let signingKey = Curve25519.Signing.PrivateKey()
    let publicKey = signingKey.publicKey.rawRepresentation
    let manifestBytes = try PluginPackageVerifier.canonicalManifest(manifest)
    let message = PluginPackageVerifier.signedMessage(manifestBytes: manifestBytes, key: publicKey)
    let signature = try signingKey.signature(for: message)
    let package = try PluginPackageVerifier.build(manifest, publicKey: publicKey, signature: signature)
    let verified = try PluginPackageVerifier.inspect(package, allowUnsigned: false)
    #expect(verified.manifest == manifest)
    #expect(verified.source == .signed)
    #expect(try verified.fingerprint == (PluginPackageVerifier.fingerprint(publicKey)))

    let changed = try PluginPackageVerifier.build(noteManifest(title: "Changed title"),
                                                  publicKey: publicKey, signature: signature)
    #expect(throws: PluginFailure.invalidSignature) {
        try PluginPackageVerifier.inspect(changed, allowUnsigned: true)
    }
}

@Test func pluginPackageRejectsUnknownEntriesRawArchiveAndOversizeInput() throws {
    let original = try PluginPackageVerifier.build(noteManifest())
    let payload = try #require(String(bytes: original, encoding: .utf8))
    let additional = Data((payload.dropLast() + #","resource":"../sample"}"#).utf8)
    let duplicate = Data((payload.dropLast() + #","schema":1}"#).utf8)
    for invalid in [additional, duplicate, Data([0x50, 0x4B, 0x03, 0x04])] {
        #expect(throws: PluginFailure.invalidPackage) {
            try PluginPackageVerifier.inspect(invalid, allowUnsigned: true)
        }
    }
    let oversized = Data(repeating: 32, count: PluginPackageVerifier.maximumBytes + 1)
    #expect(throws: PluginFailure.oversized) {
        try PluginPackageVerifier.inspect(oversized, allowUnsigned: true)
    }
}

@Test func unsignedPluginNeedsPolicyAndCannotRequestHostCapabilities() throws {
    let allowed = try PluginPackageVerifier.build(noteManifest())
    #expect(throws: PluginFailure.unsignedDisabled) {
        try PluginPackageVerifier.inspect(allowed, allowUnsigned: false)
    }
    #expect(try PluginPackageVerifier.inspect(allowed, allowUnsigned: true).source == .localDeveloper)
    let reserved = try PluginPackageVerifier.build(noteManifest(id: "com.softdeck.note"))
    #expect(throws: PluginFailure.identityConflict) {
        try PluginPackageVerifier.inspect(reserved, allowUnsigned: true)
    }
    let remote = try PluginManifest(
        id: PluginKey("com.example.some-audio"), version: PluginVersion("1.0.0"),
        name: "Audio", summary: "Audio", publisher: "Example", category: .media,
        minimumHost: PluginVersion("1.0.0"), platforms: [.iOS], permissions: [.audio],
        actions: [.init(id: "volume-down", name: "Volume Down", operation: .volumeDown)]
    )
    let unauthorized = try PluginPackageVerifier.build(remote)
    #expect(throws: PluginFailure.permissionDenied) {
        try PluginPackageVerifier.inspect(unauthorized, allowUnsigned: true)
    }
}

@Test func measuresPluginSignatureAndManifestVerification() throws {
    let manifest = try noteManifest()
    let key = Curve25519.Signing.PrivateKey()
    let bytes = try PluginPackageVerifier.canonicalManifest(manifest)
    let message = PluginPackageVerifier.signedMessage(manifestBytes: bytes, key: key.publicKey.rawRepresentation)
    let signature = try key.signature(for: message)
    let package = try PluginPackageVerifier.build(manifest, publicKey: key.publicKey.rawRepresentation,
                                                  signature: signature)
    let clock = ContinuousClock()
    let started = clock.now
    for _ in 0 ..< 100 {
        #expect(try PluginPackageVerifier.inspect(package, allowUnsigned: false).source == .signed)
    }
    print("Plugin benchmark: 100 signed package inspections, \(started.duration(to: clock.now))")
}
