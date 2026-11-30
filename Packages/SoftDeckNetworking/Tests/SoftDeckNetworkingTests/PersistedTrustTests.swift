import Foundation
import SoftDeckSecurity
import Testing

@Test func persistedTrustRejectsDuplicatePeerRecordsAndOversizedStorage() async throws {
    let fixture = try await PairingFixture()
    try await fixture.macTrust.saveVerified(fixture.mobile.peer, certificatePin: nil)
    let key = SecureStorageKey(service: "fixture", account: "pairing-trust-v1")
    let entry = try #require(try await fixture.macTrust.list().first)
    struct Record: Encodable {
        let version = 1
        let peers: [PairedDevice]
    }

    try await fixture.macStorage.write(JSONEncoder().encode(Record(peers: [entry, entry])), for: key)
    await #expect(throws: PairingError.trustPersistenceFailed) {
        try await fixture.macTrust.trustedPeer(entry.id)
    }
    try await fixture.macStorage.write(Data(repeating: 0, count: 65537), for: key)
    await #expect(throws: PairingError.trustPersistenceFailed) {
        try await fixture.macTrust.list()
    }
}

@Test func trustVerificationRejectsSnapshotCapturedBeforeRevocation() async throws {
    let fixture = try await PairingFixture()
    let peer = fixture.mobile.peer
    try await fixture.macTrust.saveVerified(peer, certificatePin: nil)
    await fixture.macStorage.pauseRead()
    async let verification: Void = fixture.macTrust.verifyPeer(peer, certificatePin: nil)
    await fixture.macStorage.waitForReadPause()
    do {
        try await fixture.macTrust.revoke(peer.id)
    } catch {
        await fixture.macStorage.resumeRead()
        throw error
    }
    await fixture.macStorage.resumeRead()
    do {
        try await verification
        Issue.record("Verification accepted a snapshot invalidated by revocation.")
    } catch let failure as PairingError {
        #expect(failure == .trustPersistenceFailed)
    }
}
