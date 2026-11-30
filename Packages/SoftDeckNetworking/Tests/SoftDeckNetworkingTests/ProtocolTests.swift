import Foundation
import SoftDeckModels
import SoftDeckNetworking
import Testing

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

@Test func representativeJSONFixturesDecodeAndRoundTrip() throws {
    let codec = ProtocolCodec()
    let hello = try codec.decode(fixture("hello"))
    #expect(hello.payload == .handshake(.hello(Hello(versions: [ProtocolCodec.currentVersion]))))
    let request = try codec.decode(fixture("action-request"))
    guard case let .action(.executionRequest(body)) = request.payload else {
        Issue.record("Expected an action request")
        return
    }
    #expect(body.typeID.rawValue == "softdeck.testing.echo")
    #expect(body.configuration.values == ["text": .string("fixture")])
    #expect(try codec.decode(codec.encode(request)) == request)
}

@Test func codecRejectsUnknownTypesVersionsInvalidPayloadsAndOversizedFrames() throws {
    let codec = ProtocolCodec()
    let source = try #require(String(data: fixture("hello"), encoding: .utf8))
    let future = Data(source.replacingOccurrences(of: #""major": 1"#, with: #""major": 2"#).utf8)
    let unknown = Data(source.replacingOccurrences(of: #""hello""#, with: #""unknown""#).utf8)
    let emptyVersions = Data(source.replacingOccurrences(of: #"[{"major": 1, "minor": 0}]"#, with: "[]").utf8)
    #expect(throws: ProtocolFailure.unsupportedVersion) { try codec.decode(future) }
    #expect(throws: ProtocolFailure.unsupportedMessage) { try codec.decode(unknown) }
    #expect(throws: ProtocolFailure.invalidPayload) { try codec.decode(emptyVersions) }
    #expect(throws: ProtocolFailure.messageTooLarge) {
        try codec.decode(Data(repeating: 32, count: ProtocolCodec.maximumMessageBytes + 1))
    }
    #expect(throws: ProtocolFailure.unsupportedVersion) {
        try codec.negotiate([ProtocolVersion(major: 1, minor: 1)])
    }
    #expect(try codec.negotiate([ProtocolVersion(major: 2, minor: 0), ProtocolCodec.currentVersion])
        == ProtocolCodec.currentVersion)
}

@Test func allWirePayloadCasesRoundTripAndRepliesRequireCorrelation() throws {
    let codec = ProtocolCodec()
    let timestamp = Date(timeIntervalSince1970: 1)
    let request = RequestID()
    let output = ActionConfiguration()
    let result = try ExecutionResult(id: ExecutionID(), status: .succeeded, startedAt: timestamp, finishedAt: timestamp)
    let action = try #require(ActionTypeID(rawValue: "softdeck.testing.echo"))
    let version = ProtocolCodec.currentVersion
    let testBytes = Data(repeating: 0, count: 16)
    let payloads: [MessagePayload] = [
        .handshake(.hello(Hello(versions: [version]))),
        .handshake(.welcome(Welcome(selectedVersion: version))),
        .handshake(.disconnect(Disconnect(reason: .normal))),
        .heartbeat(.ping(Heartbeat(sequence: 1))), .heartbeat(.pong(Heartbeat(sequence: 1))),
        .authentication(.challenge(AuthenticationChallenge(requestID: request, challenge: testBytes))),
        .authentication(.response(AuthenticationResponse(requestID: request, proof: testBytes))),
        .authentication(.result(AuthenticationResult(status: .accepted, sessionID: SessionID()))),
        .device(.information(DeviceInformation(displayName: "Desktop", platform: .macOS,
                                               operatingSystemVersion: "14.0.0", applicationVersion: "0.1.0"))),
        .device(.capabilities(DeviceCapabilitiesPayload(values: [.media, .system]))),
        .device(.status(DeviceStatus(agentStatus: .running, connectedDeviceCount: 0))),
        .action(.executionRequest(ActionRequestPayload(requestID: request, typeID: action, schemaVersion: 1,
                                                       configuration: output))),
        .action(.executionResult(ActionResultPayload(result))),
        .action(.cancellationRequest(ActionCancellationRequest(executionID: result.id))),
        .synchronization(.snapshotRequest(SnapshotRequest(knownRevision: 1))),
        .synchronization(.snapshotResponse(SnapshotResponse(revision: 2, configuration: output))),
        .synchronization(.configurationUpdate(ConfigurationUpdate(baseRevision: 2, configuration: output))),
        .synchronization(.acknowledgement(Acknowledgement(revision: 3))),
        .failure(.protocolError(ProtocolErrorPayload(code: .invalidState))),
        .failure(.validationError(ValidationErrorPayload(field: .envelope))),
        .failure(.unsupportedMessage(UnsupportedMessageError(rejectedType: "unsupported"))),
    ]
    #expect(Set(payloads.map(\.type)) == Set(MessageType.allCases))
    for payload in payloads {
        let message = MessageEnvelope(version: version, id: MessageID(), correlationID: MessageID(),
                                      timestamp: timestamp, senderID: DeviceID(), payload: payload)
        #expect(try codec.decode(codec.encode(message)) == message)
    }
    let uncorrelatedPong = MessageEnvelope(version: version, id: MessageID(), timestamp: timestamp,
                                           senderID: DeviceID(), payload: .heartbeat(.pong(Heartbeat(sequence: 1))))
    #expect(throws: ProtocolFailure.invalidEnvelope) { try codec.encode(uncorrelatedPong) }
}
