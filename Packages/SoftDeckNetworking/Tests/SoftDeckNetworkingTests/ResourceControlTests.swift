import Foundation
import SoftDeckModels
@testable import SoftDeckNetworking
import Testing

@Test func resourceWireRoundTripsAndRejectsLocatorFields() throws {
    let target = ResourceBinding(agentID: DeviceID(), resourceID: ResourceID(), mode: .open)
    let session = SessionID()
    let wire = try ControlEnvelope(.request(method: "resource.open", offset: nil, subscription: nil,
                                           event: nil, resource: target), session: session).encode()
    let frame = try ControlEnvelope.decode(wire)
    guard case let .request("resource.open", nil, nil, nil, nil, decoded) = frame.payload else {
        Issue.record("Expected a resource command")
        return
    }
    #expect(decoded == target)
    var root = try #require(JSONSerialization.jsonObject(with: wire) as? [String: Any])
    var payload = try #require(root["payload"] as? [String: Any])
    var request = try #require(payload["request"] as? [String: Any])
    var body = try #require(request["resource"] as? [String: Any])
    body["path"] = "/some/local/document.pdf"
    request["resource"] = body
    payload["request"] = request
    root["payload"] = payload
    let injected = try JSONSerialization.data(withJSONObject: root)
    #expect(throws: ControlFailure.invalidMessage) { try ControlEnvelope.decode(injected) }
    #expect(ResourceBinding(try target.action()) == target)
}

private actor ResourceInvocationTracker {
    private(set) var calls = 0
    func record() { calls += 1 }
}

@Test func resourceRouterCorrelatesAndRejectsDuplicateAndForeignSessions() async throws {
    let target = ResourceBinding(agentID: DeviceID(), resourceID: ResourceID(), mode: .open)
    let session = SessionID()
    let tracker = ResourceInvocationTracker()
    let router = ControlRouter(session: session, source: { controlTestResources() }, openResource: { incoming in
        guard incoming == target else { throw ControlFailure.resourceNotFound }
        await tracker.record()
    })
    let body = ControlPayload.request(method: "resource.open", offset: nil, subscription: nil, event: nil, resource: target)
    let request = ControlEnvelope(body, session: session)
    let (response, closes) = try await router.reply(to: request)
    #expect(!closes && response.correlationID == request.id)
    if case .response(.success) = response.payload {} else { Issue.record("Expected resource success") }
    await #expect(throws: ControlFailure.invalidMessage) { try await router.reply(to: request) }
    let foreign = ControlEnvelope(body, session: SessionID())
    await #expect(throws: ControlFailure.invalidMessage) { try await router.reply(to: foreign) }
    #expect(await tracker.calls == 1)
}
