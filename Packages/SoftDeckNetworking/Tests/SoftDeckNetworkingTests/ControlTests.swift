import Foundation
import Network
import SoftDeckModels
@testable import SoftDeckNetworking
import SoftDeckSecurity
import Testing

func controlTestResources() -> ControlResources {
    ControlResources(snapshot: .init(name: "Fixture Agent", appVersion: "1.0.0", lifecycle: "Running",
                                     capabilities: [], applicationCount: nil, permissions: nil), applications: nil)
}

private func request(_ method: ControlMethod, session: SessionID, event: String? = nil) -> ControlEnvelope {
    ControlEnvelope(.request(method: method.rawValue, offset: nil, subscription: nil, event: event), session: session)
}

@Test func controlEnvelopeRejectsInvalidBoundaryAndVersion() throws {
    let session = SessionID()
    let message = request(.snapshot, session: session)
    let bytes = try message.encode()
    #expect(try ControlEnvelope.decode(bytes).id == message.id)
    var json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    json["version"] = ["major": 99, "minor": 0]
    let unsupported = try JSONSerialization.data(withJSONObject: json)
    #expect(throws: ControlFailure.protocolMismatch) { try ControlEnvelope.decode(unsupported) }
    json["version"] = ["major": 1, "minor": 0]
    json.removeValue(forKey: "session")
    let invalid = try JSONSerialization.data(withJSONObject: json)
    #expect(throws: ControlFailure.invalidMessage) { try ControlEnvelope.decode(invalid) }
    #expect(throws: ControlFailure.messageTooLarge) {
        try ControlEnvelope.decode(Data(repeating: 0, count: ControlLimits.messageBytes + 1))
    }
}

@Test func controlRoutesAuthorizeOnlyScopedReadsAndEvents() async throws {
    let session = SessionID()
    let router = ControlRouter(session: session, source: controlTestResources)
    let snapshot = request(.snapshot, session: session)
    let reply = try await router.reply(to: snapshot).0
    #expect(reply.correlationID == snapshot.id)
    guard case let .response(.snapshot(revision)) = reply.payload else {
        Issue.record("Expected snapshot")
        return
    }
    #expect(revision.revision == 1)
    #expect(revision.snapshot.permissions == nil)
    let apps = try await router.reply(to: request(.applications, session: session)).0
    if case .response(.failure(.unauthorized)) = apps.payload {} else {
        Issue.record("Expected metadata denial")
    }
    let disabledMethods = [
        "actions.list", "actions.get", "actions.validate", "actions.availability",
        "action.execute", "action.cancel", "action.status", "action.history.list",
    ]
    for method in disabledMethods {
        let body = ControlPayload.request(method: method, offset: nil, subscription: nil, event: nil)
        let denied = try await router.reply(to: ControlEnvelope(body, session: session)).0
        if case .response(.failure(.methodNotSupported)) = denied.payload {} else {
            Issue.record("Expected action method denial")
        }
    }
    _ = try await router.reply(to: request(.subscribe, session: session, event: ControlEvent.updated.rawValue))
    #expect(try await router.event() == nil)
    await #expect(throws: ControlFailure.invalidMessage) { try await router.reply(to: snapshot) }
    await #expect(throws: ControlFailure.invalidMessage) {
        try await router.reply(to: request(.ping, session: SessionID()))
    }
}

@Test func controlRejectsExtraSessionsAndCancelsRevokedDevice() async throws {
    let registry = ControlSessions(limits: .init(authenticatedClients: 1))
    let owner = AuthenticatedSession(id: SessionID(), deviceID: DeviceID())
    let first = try #require(await registry.reserve())
    let other = try #require(await registry.reserve())
    let cancelled = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
    try await registry.authenticate(first, session: owner, name: "Trusted") {
        cancelled.continuation.yield(true)
        cancelled.continuation.finish()
    }
    await #expect(throws: ControlFailure.rateLimited) {
        try await registry.authenticate(other, session: .init(id: SessionID(), deviceID: DeviceID()),
                                        name: "Second", cancel: {})
    }
    await registry.revoke(owner.deviceID)
    var iterator = cancelled.stream.makeAsyncIterator()
    #expect(await iterator.next() == true)
    await registry.remove(first)
    #expect(await registry.sessions.isEmpty)
    #expect(await registry.pendingCount == 1)
}

@Test func controlBackoffIsBoundedAndNonsecurityFailuresCanRetry() {
    let policy = ControlBackoff()
    #expect(policy.delay(attempt: 0, random: 0) == .milliseconds(800))
    #expect(policy.delay(attempt: 9, random: 1) == .seconds(30))
    #expect(policy.delay(attempt: 10, random: 0.5) == nil)
    #expect(policy.delay(attempt: 0, random: .nan) == nil)
    #expect(ControlFailure.endpointNotFound.mayReconnect)
    #expect(!ControlFailure.identityMismatch.mayReconnect)
    #expect(!ControlFailure.deviceRevoked.mayReconnect)
}

@Test func discoveryOnlyConstructsLocalQualifiedSecureURLs() throws {
    let url = try #require(ControlDiscovery.webSocketURL(host: "Desk-Mac.local.", port: 7443))
    #expect(url.absoluteString == "wss://desk-mac.local.:7443/")
    #expect(ControlDiscovery.webSocketURL(host: "desk.example.com.", port: 7443) == nil)
    #expect(ControlDiscovery.webSocketURL(host: "desk.local@elsewhere", port: 7443) == nil)
    #expect(ControlDiscovery.webSocketURL(host: "desk.local.", port: 0) == nil)
}

private struct RequestTestWire: ControlWire {
    let sent = AsyncStream<ControlEnvelope>.makeStream(bufferingPolicy: .bufferingOldest(ControlLimits.requests))

    func send(_ data: Data) async throws {
        try sent.continuation.yield(ControlEnvelope.decode(data))
    }

    func receive() async throws -> Data {
        throw ControlFailure.sessionClosed
    }

    func ping() async throws -> Duration {
        .milliseconds(4)
    }

    func abort() {
        sent.continuation.finish()
    }
}

@Test func controlIgnoresUnknownDuplicateAndForeignResponses() async throws {
    let wire = RequestTestWire()
    defer { wire.abort() }
    let session = SessionID()
    let requests = ControlRequests(session: session, wire: wire)
    async let result = requests.request(.ping)
    var iterator = wire.sent.stream.makeAsyncIterator()
    let request = try #require(await iterator.next())
    try await requests.deliver(ControlEnvelope(.response(.failure(.unauthorized)), session: session,
                                               replyingTo: MessageID()))
    let foreign = ControlEnvelope(.response(.failure(.unauthorized)), session: SessionID(), replyingTo: request.id)
    await #expect(throws: ControlFailure.invalidMessage) { try await requests.deliver(foreign) }
    let correct = ControlEnvelope(.response(.success), session: session, replyingTo: request.id)
    try await requests.deliver(correct)
    try await requests.deliver(correct)
    let actual = try await result
    #expect(actual == .success)
    #expect(await requests.count == 0)
}

@Test func controlReleasesPendingRequestsAfterTimeoutOrCancellation() async throws {
    let wire = RequestTestWire()
    defer { wire.abort() }
    let requests = ControlRequests(session: SessionID(), wire: wire)
    await #expect(throws: ControlFailure.requestTimeout) { try await requests.request(.ping, timeout: .zero) }
    #expect(await requests.count == 0)
    let operation = Task { try await requests.request(.ping) }
    var iterator = wire.sent.stream.makeAsyncIterator()
    _ = await iterator.next()
    _ = await iterator.next()
    operation.cancel()
    await #expect(throws: CancellationError.self) { try await operation.value }
    #expect(await requests.count == 0)
}

@Test func controlProofRejectsOtherRoleChannelSessionAndKey() async throws {
    let fixture = try await PairingFixture()
    let session = SessionID()
    let nonce = Data(repeating: 3, count: 32)
    let channel = Data(repeating: 4, count: 32)
    let proof = try ControlProof(session: session, nonce: nonce, exporter: channel,
                                 mobile: fixture.mobile.peer.id, agent: fixture.mac.peer.id)
    let signature = try fixture.mobile.sign(proof.bytes(.client))
    try fixture.mobile.peer.verify(signature, message: proof.bytes(.client))
    #expect(throws: PairingError.self) { try fixture.mac.peer.verify(signature, message: proof.bytes(.client)) }
    #expect(throws: PairingError.self) { try fixture.mobile.peer.verify(signature, message: proof.bytes(.server)) }
    let other = try ControlProof(session: session, nonce: nonce, exporter: Data(repeating: 9, count: 32),
                                 mobile: fixture.mobile.peer.id, agent: fixture.mac.peer.id)
    #expect(throws: PairingError.self) { try fixture.mobile.peer.verify(signature, message: other.bytes(.client)) }
    let replacement = try ControlProof(session: SessionID(), nonce: nonce, exporter: channel,
                                       mobile: fixture.mobile.peer.id, agent: fixture.mac.peer.id)
    #expect(throws: PairingError.self) {
        try fixture.mobile.peer.verify(signature, message: replacement.bytes(.client))
    }
}

private actor ChangingControlResources {
    var name = "Beginning"

    func rename(_ name: String) {
        self.name = name
    }

    func value() -> ControlResources {
        ControlResources(snapshot: .init(name: name, appVersion: "1.0.0", lifecycle: "Running",
                                         capabilities: [], applicationCount: nil, permissions: nil), applications: nil)
    }
}

@Test func controlSubscriptionsPublishOnlyNewRevisions() async throws {
    let settings = ChangingControlResources()
    let session = SessionID()
    let router = ControlRouter(session: session, source: { await settings.value() })
    let denied = try await router.reply(to: request(.subscribe, session: session, event: "*")).0
    guard case .response(.failure(.unauthorized)) = denied.payload else {
        Issue.record("Unexpected wildcard authorization")
        return
    }
    let initial = try await router.reply(to: request(.snapshot, session: session)).0
    let subscribe = request(.subscribe, session: session, event: ControlEvent.updated.rawValue)
    let registered = try await router.reply(to: subscribe).0
    #expect(try await router.event() == nil)
    await settings.rename("Changed")
    let update = try #require(await router.event())
    guard case let .response(.snapshot(snapshot)) = initial.payload,
          case let .response(.subscription(expectedID)) = registered.payload,
          case let .event(.updated, id, revision) = update.payload
    else {
        Issue.record("Expected snapshot, subscription and revision")
        return
    }
    #expect(revision.snapshot.name == "Changed")
    #expect(revision.follows(snapshot))
    #expect(id == expectedID)
    #expect(try await router.event() == nil)
}

@Test func documentedControlPingFixtureRoundTrips() throws {
    let url = try #require(Bundle.module.url(forResource: "control-ping-v1", withExtension: "json",
                                             subdirectory: "Fixtures"))
    let message = try ControlEnvelope.decode(Data(contentsOf: url))
    guard case let .request(method, nil, nil, nil, nil, nil) = message.payload else {
        Issue.record("Fixture payload is not a system ping")
        return
    }
    #expect(method == ControlMethod.ping.rawValue)
    #expect(try ControlEnvelope.decode(message.encode()).session == message.session)
}

@Test func controlRejectsPlaintextAndOrdinaryRequestsBeforeAuthentication() async throws {
    let url = try #require(URL(string: "ws://localhost:7777/"))
    #expect(throws: ControlFailure.protocolMismatch) {
        try WebSocketTransport.makeClient(endpoint: .url(url), pin: Data(repeating: 0, count: 32))
    }
    let fixture = try await PairingFixture()
    let binding = Data(repeating: 1, count: 32)
    let auth = ControlAuthentication(local: fixture.mac, trust: fixture.macTrust, channelBinding: binding)
    let ordinary = try request(.snapshot, session: SessionID()).encode()
    await #expect(throws: ControlFailure.authenticationFailed) {
        try await auth.server(AuthenticationInput(bytes: ordinary))
    }
    let unpaired = try ControlEnvelope(.hello(device: fixture.mobile.peer.id)).encode()
    await #expect(throws: ControlFailure.deviceNotTrusted) {
        try await auth.server(AuthenticationInput(bytes: unpaired))
    }
}

private struct AuthenticationInput: ControlWire {
    let bytes: Data
    func send(_: Data) async throws {
        throw ControlFailure.invalidMessage
    }

    func receive() async throws -> Data {
        bytes
    }

    func ping() async throws -> Duration {
        throw ControlFailure.sessionClosed
    }

    func abort() {}
}

@Test func typedAudioRequiresRegisteredHandlerAndRejectsMixingRequestFields() async throws {
    let session = SessionID()
    let command = ControlPayload.request(method: ControlMethod.actionExecute.rawValue, offset: nil,
                                         subscription: nil, event: nil, audio: .mute)
    let frame = ControlEnvelope(command, session: session)
    let decoded = try ControlEnvelope.decode(frame.encode())
    let closed = ControlRouter(session: session, source: controlTestResources)
    let denied = try await closed.reply(to: decoded).0
    guard case .response(.failure(.methodNotSupported)) = denied.payload else {
        Issue.record("Audio should require explicit composition")
        return
    }
    let invalid = ControlPayload.request(method: ControlMethod.snapshot.rawValue, offset: nil,
                                         subscription: nil, event: nil, audio: .mute)
    #expect(throws: ControlFailure.invalidMessage) {
        try ControlEnvelope(invalid, session: session).encode()
    }
    let otherSession = ControlEnvelope(command, session: SessionID())
    await #expect(throws: ControlFailure.invalidMessage) { try await closed.reply(to: otherSession) }
}

@Test func typedAudioPropagatesAuthorizationFailureAndRejectsReplay() async throws {
    let session = SessionID()
    let router = ControlRouter(session: session, source: controlTestResources) { action in
        #expect(action == .unmute)
        throw ControlFailure.unauthorized
    }
    let command = ControlPayload.request(method: ControlMethod.actionExecute.rawValue, offset: nil,
                                         subscription: nil, event: nil, audio: .unmute)
    let frame = ControlEnvelope(command, session: session)
    let response = try await router.reply(to: frame).0
    if case .response(.failure(.unauthorized)) = response.payload {} else {
        Issue.record("Expected a denied audio request")
    }
    #expect(response.correlationID == frame.id)
    await #expect(throws: ControlFailure.invalidMessage) { try await router.reply(to: frame) }
    let limited = try await router.reply(to: ControlEnvelope(command, session: session)).0
    if case .response(.failure(.rateLimited)) = limited.payload {} else {
        Issue.record("Expected rate limit")
    }
}

@Test func activeApplicationContextUsesOptionalBoundedSnapshotField() throws {
    func snapshot(_ app: String?) -> ControlSnapshot {
        ControlSnapshot(name: "Agent", appVersion: "1", lifecycle: "Ready", capabilities: [],
                        applicationCount: nil, permissions: nil, activeApplication: app)
    }
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    let old = try encoder.encode(snapshot(nil))
    #expect(try decoder.decode(ControlSnapshot.self, from: old).activeApplication == nil)
    let new = snapshot("com.apple.finder")
    try new.validate()
    #expect(try decoder.decode(ControlSnapshot.self, from: encoder.encode(new)) == new)
    #expect(throws: ControlFailure.invalidMessage) { try snapshot("/private/document.txt").validate() }
}

private actor StudioReadGate {
    private var allowed = false

    func set(_ value: Bool) {
        allowed = value
    }

    func deck() throws -> ControlStudioDeck {
        guard allowed else { throw ControlFailure.unauthorized }
        return try ControlStudioDeck(deck: DeckID(), revision: 2, document: Data("Fixture".utf8))
    }
}

@Test func studioDeckRouteNeedsScopedGrantAndUsesTheExistingEnvelope() async throws {
    let session = SessionID()
    let gate = StudioReadGate()
    let router = ControlRouter(session: session, source: controlTestResources, studioDeck: { try await gate.deck() })
    let initial = try await router.reply(to: request(.studioDeck, session: session)).0
    guard case .response(.failure(.unauthorized)) = initial.payload else {
        Issue.record("A session without the Studio grant must be denied")
        return
    }
    await gate.set(true)
    let granted = try await router.reply(to: request(.studioDeck, session: session)).0
    let wire = try ControlEnvelope.decode(granted.encode())
    guard case let .response(.studioDeck(value)) = wire.payload else {
        Issue.record("Expected a typed Studio deck")
        return
    }
    #expect(value.revision == 2)
    let other = ControlRouter(session: SessionID(), source: controlTestResources)
    let unrelatedSession = SessionID()
    await #expect(throws: ControlFailure.invalidMessage) {
        try await other.reply(to: request(.studioDeck, session: unrelatedSession))
    }
    await gate.set(false)
    let revoked = try await router.reply(to: request(.studioDeck, session: session)).0
    if case .response(.failure(.unauthorized)) = revoked.payload {} else {
        Issue.record("Expected revoked access")
    }
}

@Test func studioDeckRejectsOversizeAndMalformedRevision() throws {
    let payload = Data(repeating: 0, count: ControlStudioDeck.maximumBytes + 1)
    #expect(throws: ControlFailure.messageTooLarge) {
        try ControlStudioDeck(deck: DeckID(), revision: 1, document: payload)
    }
    #expect(throws: ControlFailure.invalidMessage) {
        try ControlStudioDeck(deck: DeckID(), revision: -1, document: Data([0]))
    }
}
