import Foundation
import SoftDeckModels
@testable import SoftDeckNetworking
import Testing

@Test func windowsControlFixturesMatchSwiftV1() throws {
    let fixtureDirectory = try #require(Bundle.module.resourceURL?.appending(path: "Fixtures"))
    let message = try Data(contentsOf: fixtureDirectory.appending(path: "windows-control-request.json"))
    let envelope = try ControlEnvelope.decode(message)
    guard case .request("action.execute", nil, nil, nil, .volumeDown, nil) = envelope.payload else {
        Issue.record("Expected the shared volume action.")
        return
    }
    let session = try #require(envelope.session)
    let mobile = try #require(UUID(uuidString: "20000000-0000-0000-0000-000000000002"))
    let agent = try #require(UUID(uuidString: "30000000-0000-0000-0000-000000000003"))
    let proof = try ControlProof(session: session, nonce: Data(32 ..< 64), exporter: Data(0 ..< 32),
                                 mobile: DeviceID(mobile), agent: DeviceID(agent))
    let hex = proof.bytes(.client).map { String(format: "%02x", $0) }.joined()
    let proofFile = fixtureDirectory.appending(path: "windows-control-proof.hex")
    let expected = try String(contentsOf: proofFile, encoding: .utf8)
    #expect(hex == expected.trimmingCharacters(in: .whitespacesAndNewlines))
    #expect(envelope.timestamp.timeIntervalSinceReferenceDate == 800_000_000.5)
}
