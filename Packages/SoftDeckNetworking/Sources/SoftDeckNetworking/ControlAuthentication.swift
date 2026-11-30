import Foundation
import SoftDeckModels
import SoftDeckSecurity

struct ControlAuthentication {
    let local: LocalPairingIdentity
    let trust: PairingTrustStore
    let channelBinding: Data

    func client(_ wire: any ControlWire, expected: PairedDevice) async throws -> AuthenticatedSession {
        try local.peer.validateMobileController()
        try expected.peer.validateDesktopAgent()
        guard expected.status == .trusted else { throw ControlFailure.deviceRevoked }
        try await wire.send(ControlEnvelope(.hello(device: local.peer.id)).encode())
        let message = try await read(wire)
        guard let id = message.session, case let .challenge(agent, nonce, signature) = message.payload,
              agent == expected.id else { throw ControlFailure.authenticationFailed }
        let proof = try ControlProof(session: id, nonce: nonce, exporter: channelBinding,
                                     mobile: local.peer.id, agent: agent)
        try verify(expected.peer, signature: signature, proof: proof.bytes(.challenge))
        let answer = try local.sign(proof.bytes(.client))
        try await wire.send(ControlEnvelope(.proof(signature: answer), session: id).encode())
        let final = try await read(wire)
        guard final.session == id, case let .authenticated(signature) = final.payload else {
            throw ControlFailure.authenticationFailed
        }
        try verify(expected.peer, signature: signature, proof: proof.bytes(.server))
        try await recheck(expected)
        try Task.checkCancellation()
        return AuthenticatedSession(id: id, deviceID: agent)
    }

    func server(_ wire: any ControlWire) async throws -> (AuthenticatedSession, PairedDevice) {
        try local.peer.validate(platform: .macOS)
        let message = try await read(wire)
        guard case let .hello(device) = message.payload else { throw ControlFailure.authenticationFailed }
        let peer = try await trusted(device)
        try peer.peer.validateMobileController()
        let id = SessionID()
        let nonce = try PairingRandom.nonce()
        let proof = try ControlProof(session: id, nonce: nonce, exporter: channelBinding,
                                     mobile: device, agent: local.peer.id)
        let challenge = try local.sign(proof.bytes(.challenge))
        let body = ControlPayload.challenge(agent: local.peer.id, nonce: nonce, signature: challenge)
        try await wire.send(ControlEnvelope(body, session: id).encode())
        let answer = try await read(wire)
        guard answer.session == id, case let .proof(signature) = answer.payload else {
            throw ControlFailure.authenticationFailed
        }
        try verify(peer.peer, signature: signature, proof: proof.bytes(.client))
        try await recheck(peer)
        try Task.checkCancellation()
        let accepted = try local.sign(proof.bytes(.server))
        try await wire.send(ControlEnvelope(.authenticated(signature: accepted), session: id).encode())
        return (AuthenticatedSession(id: id, deviceID: peer.id), peer)
    }

    func recheck(_ expected: PairedDevice) async throws {
        let current = try await trusted(expected.id)
        guard current.peer.publicKey == expected.peer.publicKey, current.certificatePin == expected.certificatePin
        else { throw ControlFailure.identityMismatch }
    }

    private func trusted(_ id: DeviceID) async throws -> PairedDevice {
        do {
            guard let entry = try await trust.trustedPeer(id) else { throw ControlFailure.deviceNotTrusted }
            return entry
        } catch PairingError.revoked {
            throw ControlFailure.deviceRevoked
        }
    }

    private func read(_ wire: any ControlWire) async throws -> ControlEnvelope {
        try await ControlEnvelope.decode(wire.receive())
    }

    private func verify(_ peer: PairingPeer, signature: Data, proof: Data) throws {
        do {
            try peer.verify(signature, message: proof)
        } catch {
            throw ControlFailure.authenticationFailed
        }
    }
}

struct ControlProof {
    enum Role: UInt8 { case challenge = 1, client, server }

    let transcript: Data

    init(session: SessionID, nonce: Data, exporter: Data, mobile: DeviceID, agent: DeviceID) throws {
        guard nonce.count == 32, exporter.count == 32 else { throw ControlFailure.authenticationFailed }
        // All variable data has an exact fixed size. UUIDs are canonical 36-byte lowercase ASCII.
        let ids = [session.rawValue, mobile.rawValue, agent.rawValue]
        let identifierBytes = ids.flatMap { $0.uuidString.lowercased().utf8 }
        transcript = Data("SoftDeck authenticated control".utf8) + Data([1, 0]) + exporter + nonce
            + Data(identifierBytes)
    }

    func bytes(_ role: Role) -> Data {
        Data([role.rawValue]) + transcript
    }
}
