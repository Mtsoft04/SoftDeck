import Foundation
import Network
import SoftDeckModels
@testable import SoftDeckNetworking
import SoftDeckSecurity
import Testing

actor FixturePairingStorage: SecureStorage {
    private var data: [SecureStorageKey: Data] = [:]
    private var writesFail = false
    private var pauseNextRead = false
    private var pausedRead: CheckedContinuation<Void, Never>?
    private var waitingForPause: CheckedContinuation<Void, Never>?

    func read(_ key: SecureStorageKey) async -> Data? {
        let snapshot = data[key]
        if pauseNextRead {
            pauseNextRead = false
            await withCheckedContinuation {
                pausedRead = $0
                waitingForPause?.resume()
                waitingForPause = nil
            }
        }
        return snapshot
    }

    func pauseRead() {
        pauseNextRead = true
    }

    func waitForReadPause() async {
        if pausedRead == nil {
            await withCheckedContinuation { waitingForPause = $0 }
        }
    }

    func resumeRead() {
        pausedRead?.resume()
        pausedRead = nil
    }

    func write(_ bytes: Data, for key: SecureStorageKey) throws {
        if writesFail {
            throw PairingError.keychainUnavailable
        }
        data[key] = bytes
    }

    func remove(_ key: SecureStorageKey) {
        data.removeValue(forKey: key)
    }

    func failWrites() {
        writesFail = true
    }
}

private struct FixturePairingLink: PairingLink {
    let transport: InMemoryTransport

    func send(_ message: PairingMessage) async throws {
        try await transport.send(message.encoded())
    }

    func receive() async throws -> PairingMessage {
        try await PairingMessage.decode(transport.receive())
    }
}

struct PairingFixture {
    let mobile: LocalPairingIdentity
    let mac: LocalPairingIdentity
    let mobileStorage = FixturePairingStorage()
    let macStorage = FixturePairingStorage()
    let mobileTrust: PairingTrustStore
    let macTrust: PairingTrustStore

    init() async throws {
        let storage = FixturePairingStorage()
        mobile = try await PairingIdentityStore(storage: storage, namespace: "fixture.mobile").load(
            name: "Fixture iPhone", platform: .iOS, hasExistingTrust: false
        )
        mac = try await PairingIdentityStore(storage: storage, namespace: "fixture.mac").load(
            name: "Fixture Mac", platform: .macOS, hasExistingTrust: false
        )
        mobileTrust = PairingTrustStore(storage: mobileStorage, namespace: "fixture")
        macTrust = PairingTrustStore(storage: macStorage, namespace: "fixture")
    }

    func invitation(pin: Data = Data(repeating: 1, count: 32)) throws -> PairingInvitation {
        try PairingInvitation(pin: pin, service: "SoftDeck Test", expires: Date().addingTimeInterval(60))
    }
}

@Test func pairingEndpointValidationRejectsInvalidAndPublicDestinations() throws {
    _ = try PairingBonjour.manual(host: "192.168.1.2", port: "1234")
    _ = try PairingBonjour.manual(host: "[fd00::4]", port: "1234")
    _ = try PairingBonjour.manual(host: "agent.local", port: "65535")
    for value in ["https://agent.local", "agent..local", "8.8.8.8", "2001:4860::1", "example.net"] {
        #expect(throws: PairingError.invalidEndpoint) { try PairingBonjour.manual(host: value, port: "443") }
    }
    #expect(throws: PairingError.invalidEndpoint) { try PairingBonjour.manual(host: "agent.local", port: "0") }
}

@Test func pairingInvitationIsBoundedExpiresAndBindsTheWholeChannel() throws {
    let pin = Data(repeating: 9, count: 32)
    let original = try PairingInvitation(pin: pin, service: "Fixture", expires: Date().addingTimeInterval(40))
    let decoded = try PairingInvitation(text: original.text())
    #expect(decoded.pin == pin)
    #expect(decoded.id == original.id)
    let channel = Data(repeating: 3, count: 32)
    let proof = original.proof(exporter: channel)
    #expect(decoded.allows(proof, exporter: channel))
    #expect(!decoded.allows(proof, exporter: Data(repeating: 6, count: 32)))
    #expect(throws: PairingError.expiredInvitation) {
        try decoded.validate(now: decoded.expires)
    }
    #expect(throws: PairingError.invalidInvitation) {
        try PairingInvitation(text: String(repeating: "x", count: PairingLimits.invitationBytes + 1))
    }
    #expect(throws: PairingError.invalidMessage) {
        try PairingMessage.decode(Data(repeating: 0, count: PairingLimits.messageBytes + 1))
    }
}

@Test func identityProofRejectsChangedTranscriptAndOtherSignaturePurpose() async throws {
    let fixture = try await PairingFixture()
    let invite = UUID()
    let exporter = Data(repeating: 4, count: 32)
    let nonce = Data(repeating: 2, count: 32)
    let transcript = try PairingTranscript(invitation: invite, exporter: exporter, nonce: nonce,
                                           mobile: fixture.mobile.peer, mac: fixture.mac.peer)
    let proof = try fixture.mobile.sign(transcript.message(.mobileProof))
    try fixture.mobile.peer.verify(proof, message: transcript.message(.mobileProof))
    #expect(throws: PairingError.verificationMismatch) {
        try fixture.mobile.peer.verify(proof, message: transcript.message(.mobileConfirmation))
    }
    let tampered = try PairingTranscript(invitation: UUID(), exporter: exporter, nonce: nonce,
                                         mobile: fixture.mobile.peer, mac: fixture.mac.peer)
    #expect(throws: PairingError.verificationMismatch) {
        try fixture.mobile.peer.verify(proof, message: tampered.message(.mobileProof))
    }
    #expect(throws: PairingError.invalidMessage) {
        try PairingTranscript(invitation: invite, exporter: exporter, nonce: Data(),
                              mobile: fixture.mobile.peer, mac: fixture.mac.peer)
    }
}

@Test func rateLimitBoundsPendingGlobalAndPerHostRequestsThenConsumesInvitation() async throws {
    let gate = PairingAdmission()
    for index in 0 ..< PairingLimits.connections {
        #expect(await gate.reserve(host: "fixture-\(index)"))
    }
    #expect(await !gate.reserve(host: "extra"))
    await gate.release()
    for _ in 0 ..< PairingLimits.perHostBudget {
        #expect(await gate.reserve(host: "repeated"))
        await gate.release()
    }
    #expect(await !gate.reserve(host: "repeated"))
    let invitation = try PairingInvitation(pin: Data(repeating: 2, count: 32), service: "Fixture",
                                           expires: Date().addingTimeInterval(60))
    try await gate.claim(invitation)
    await #expect(throws: PairingError.invalidInvitation) { try await gate.claim(invitation) }
    #expect(await !gate.reserve(host: "new"))
    let budget = PairingAdmission()
    for index in 0 ..< PairingLimits.requestBudget {
        #expect(await budget.reserve(host: "new-\(index)"))
        await budget.release()
    }
    #expect(await !budget.reserve(host: "any"))
}

@Test func mutualPairingPersistsBothPeersAndRevocationSurvivesNewStoreInstance() async throws {
    let fixture = try await PairingFixture()
    try await exercise(fixture, approveMac: true)
    #expect(try await fixture.mobileTrust.list().first?.id == fixture.mac.peer.id)
    #expect(try await fixture.macTrust.list().first?.id == fixture.mobile.peer.id)
    let reopened = PairingTrustStore(storage: fixture.macStorage, namespace: "fixture")
    try await reopened.revoke(fixture.mobile.peer.id)
    await #expect(throws: PairingError.revoked) {
        try await fixture.macTrust.saveVerified(fixture.mobile.peer, certificatePin: nil)
    }
    try await reopened.allowNewPairing(fixture.mobile.peer.id)
    #expect(try await reopened.list().isEmpty)
}

@Test func rejectionAndUnsuccessfulAgentPersistenceDoNotCreateMobileTrust() async throws {
    let rejected = try await PairingFixture()
    await #expect(throws: PairingError.rejected) { try await exercise(rejected, approveMac: false) }
    #expect(try await rejected.macTrust.list().isEmpty)
    #expect(try await rejected.mobileTrust.list().isEmpty)
    let failed = try await PairingFixture()
    await failed.macStorage.failWrites()
    await #expect(throws: PairingError.trustPersistenceFailed) { try await exercise(failed, approveMac: true) }
    #expect(try await failed.mobileTrust.list().isEmpty)
}

@Test func pairingTrustRefusesChangedKeysAndMissingLocalIdentityCannotRegenerate() async throws {
    let fixture = try await PairingFixture()
    try await fixture.macTrust.saveVerified(fixture.mobile.peer, certificatePin: nil)
    let identityStore = PairingIdentityStore(storage: FixturePairingStorage(), namespace: "replacement")
    let replacement = try await identityStore.load(name: "Replacement", platform: .iOS,
                                                   preferredID: fixture.mobile.peer.id, hasExistingTrust: false)
    await #expect(throws: PairingError.identityConflict) {
        try await fixture.macTrust.verifyPeer(replacement.peer, certificatePin: nil)
    }
    let missing = PairingIdentityStore(storage: FixturePairingStorage(), namespace: "missing")
    await #expect(throws: PairingError.keychainUnavailable) {
        try await missing.load(name: "Missing", platform: .macOS, hasExistingTrust: true)
    }
}

private func exercise(_ fixture: PairingFixture, approveMac: Bool) async throws {
    let (mobile, mac) = InMemoryTransport.pair()
    try await mobile.connect()
    try await mac.connect()
    let invite = try fixture.invitation()
    let exporter = Data(repeating: 9, count: 32)
    let gate = PairingAdmission()
    try await withThrowingTaskGroup(of: Void.self) { tasks in
        tasks.addTask {
            let handshake = PairingHandshake(exporter: exporter, invitation: invite,
                                             identity: fixture.mac, trust: fixture.macTrust)
            let claim: @Sendable () async throws -> Void = { try await gate.claim(invite) }
            _ = try await handshake.mac(FixturePairingLink(transport: mac), claim: claim, approve: { _ in approveMac })
        }
        tasks.addTask {
            let handshake = PairingHandshake(exporter: exporter, invitation: invite,
                                             identity: fixture.mobile, trust: fixture.mobileTrust)
            _ = try await handshake.mobile(FixturePairingLink(transport: mobile)) { _ in true }
        }
        defer { tasks.cancelAll() }
        while try await tasks.next() != nil {}
    }
}

#if os(macOS)
    import Security

    @available(macOS 15, *)
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SOFTDECK_TEST_TLS_IDENTITY"] != nil))
    func tlsLoopbackCompletesPairingAndRejectsUnknownCertificate() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["SOFTDECK_TEST_TLS_IDENTITY"])
        let fixture = try await PairingFixture()
        let server = try importTestIdentity(path)
        server.parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: server.parameters)
        let ready = AsyncStream<UInt16>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let clients = AsyncStream<NWConnection>.makeStream(bufferingPolicy: .bufferingOldest(2))
        listener.stateUpdateHandler = { [weak listener] state in
            switch state {
            case .ready:
                if let port = listener?.port?.rawValue {
                    ready.continuation.yield(port)
                }
                ready.continuation.finish()
            case .failed, .cancelled: ready.continuation.finish()
            default: break
            }
        }
        listener.newConnectionHandler = { connection in
            if case .enqueued = clients.continuation.yield(connection) {} else {
                connection.cancel()
            }
        }
        listener.start(queue: DispatchQueue(label: "softdeck.fixture.listener"))
        defer {
            listener.cancel()
            clients.continuation.finish()
        }
        var ports = ready.stream.makeAsyncIterator()
        let port = try #require(await ports.next())
        let endpoint = try PairingBonjour.manual(host: "127.0.0.1", port: String(port))
        let invitation = try fixture.invitation(pin: server.pin)
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await serveTLSClients(clients.stream, fixture: fixture, invitation: invitation)
            }
            group.addTask {
                _ = try await PairingClient().pair(endpoint: endpoint, invitation: invitation,
                                                   identity: fixture.mobile, trust: fixture.mobileTrust) { _ in true }
                let other = try fixture.invitation(pin: Data(repeating: 0, count: 32))
                await #expect(throws: PairingError.tlsVerificationFailed) {
                    try await PairingClient().pair(endpoint: endpoint, invitation: other,
                                                   identity: fixture.mobile, trust: fixture.mobileTrust) { _ in true }
                }
            }
            defer { group.cancelAll() }
            while try await group.next() != nil {}
        }
        #expect(try await fixture.macTrust.list().count == 1)
        #expect(try await fixture.mobileTrust.list().count == 1)
    }

    private func serveTLSClients(
        _ clients: AsyncStream<NWConnection>, fixture: PairingFixture, invitation: PairingInvitation
    ) async throws {
        var accepted = clients.makeAsyncIterator()
        let connection = try #require(await accepted.next())
        let channel = PairingTLSChannel(connection: connection)
        _ = try await channel.run(timeout: .seconds(10)) { exporter in
            let handshake = PairingHandshake(exporter: exporter, invitation: invitation,
                                             identity: fixture.mac, trust: fixture.macTrust)
            return try await handshake.mac(channel, claim: {}, approve: { _ in true })
        }
        let stranger = try #require(await accepted.next())
        let rejected = PairingTLSChannel(connection: stranger)
        do {
            try await rejected.run(timeout: .seconds(5)) { _ in throw PairingError.invalidMessage }
        } catch let error as PairingError {
            #expect(error != .invalidMessage)
        }
    }

    @available(macOS 15, *)
    func importTestIdentity(_ path: String) throws -> PairingServerIdentity {
        let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
        let options: [String: Any] = [
            kSecImportExportPassphrase as String: "softdeck-local-test",
            kSecImportToMemoryOnly as String: true,
        ]
        var items: CFArray?
        let status = SecPKCS12Import(bytes as CFData, options as CFDictionary, &items)
        guard status == errSecSuccess, let imported = (items as? [[String: Any]])?.first,
              let raw = imported[kSecImportItemIdentity as String] else { throw PairingError.tlsIdentityUnavailable }
        let identity = raw as CFTypeRef
        guard CFGetTypeID(identity) == SecIdentityGetTypeID() else { throw PairingError.tlsIdentityUnavailable }
        return try PairingServerIdentity(identity: unsafeDowncast(identity, to: SecIdentity.self))
    }
#endif

private struct OneMessagePairingLink: PairingLink {
    let first: PairingMessage
    func send(_: PairingMessage) async throws {
        throw PairingError.invalidMessage
    }

    func receive() async throws -> PairingMessage {
        first
    }
}

@Test func agentRejectsUnsupportedVersionAndWrongOrderBeforeApproval() async throws {
    let fixture = try await PairingFixture()
    let invite = try fixture.invitation()
    let binding = Data(repeating: 4, count: 32)
    let handshake = PairingHandshake(exporter: binding, invitation: invite,
                                     identity: fixture.mac, trust: fixture.macTrust)
    let old = PairingMessage.hello(version: 0, invitation: invite.id, proof: invite.proof(exporter: binding),
                                   peer: fixture.mobile.peer)
    await #expect(throws: PairingError.protocolMismatch) {
        try await handshake.mac(OneMessagePairingLink(first: old), claim: {}, approve: { _ in false })
    }
    let unexpected = PairingMessage.confirmation(signature: Data())
    await #expect(throws: PairingError.invalidMessage) {
        try await handshake.mac(OneMessagePairingLink(first: unexpected), claim: {}, approve: { _ in false })
    }
    #expect(try await fixture.macTrust.list().isEmpty)
}
