import Foundation
import Network
import SoftDeckSecurity

public struct PairingReview: Sendable {
    public let peer: PairingPeer
    public let code: String
}

public typealias PairingApproval = @Sendable (PairingReview) async -> Bool

public struct PairingClient: Sendable {
    public init() {}

    public func pair(
        endpoint: NWEndpoint, invitation: PairingInvitation, identity: LocalPairingIdentity,
        trust: PairingTrustStore, approve: @escaping PairingApproval
    ) async throws -> PairingPeer {
        try invitation.validate()
        let channel = try PairingTLSChannel.client(endpoint: endpoint, pin: invitation.pin)
        return try await channel.run { exporter in
            let handshake = PairingHandshake(exporter: exporter, invitation: invitation,
                                             identity: identity, trust: trust)
            return try await handshake.mobile(channel, approve: approve)
        }
    }
}

struct PairingHandshake {
    let exporter: Data
    let invitation: PairingInvitation
    let identity: LocalPairingIdentity
    let trust: PairingTrustStore

    func mobile(_ channel: any PairingLink, approve: PairingApproval) async throws -> PairingPeer {
        try identity.peer.validateMobileController()
        try await channel.send(.hello(version: 1, invitation: invitation.id,
                                      proof: invitation.proof(exporter: exporter), peer: identity.peer))
        guard case let .challenge(nonce, peer, signature) = try await channel.receive()
        else { throw PairingError.invalidMessage }
        let transcript = try PairingTranscript(invitation: invitation.id, exporter: exporter, nonce: nonce,
                                               mobile: identity.peer, mac: peer)
        try peer.verify(signature, message: transcript.message(.macChallenge))
        try await trust.verifyPeer(peer, certificatePin: invitation.pin)
        try await channel.send(.proof(signature: identity.sign(transcript.message(.mobileProof))))

        guard await approve(PairingReview(peer: peer, code: transcript.comparisonCode)) else {
            throw PairingError.rejected
        }
        try Task.checkCancellation()
        let approval = try await channel.receive()
        if case .rejected = approval {
            throw PairingError.rejected
        }
        guard case let .approval(signature) = approval else { throw PairingError.invalidMessage }
        try peer.verify(signature, message: transcript.message(.macApproval))
        try await channel.send(.confirmation(signature: identity.sign(transcript.message(.mobileConfirmation))))
        guard case let .acknowledgement(signature) = try await channel.receive()
        else { throw PairingError.invalidMessage }
        try peer.verify(signature, message: transcript.message(.macAcknowledgement))
        try Task.checkCancellation()
        try invitation.validate()
        try await trust.saveVerified(peer, certificatePin: invitation.pin)
        try await channel.send(.receipt(signature: identity.sign(transcript.message(.mobileReceipt))))
        return peer
    }

    func mac(
        _ channel: any PairingLink, claim: @Sendable () async throws -> Void, approve: PairingApproval
    ) async throws -> PairingPeer {
        guard case let .hello(version, request, proof, peer) = try await channel.receive()
        else { throw PairingError.invalidMessage }
        guard version == PairingLimits.version else { throw PairingError.protocolMismatch }
        try invitation.validate()
        guard request == invitation.id, invitation.allows(proof, exporter: exporter)
        else { throw PairingError.invalidInvitation }
        let nonce = try PairingRandom.nonce()
        let transcript = try PairingTranscript(invitation: request, exporter: exporter, nonce: nonce,
                                               mobile: peer, mac: identity.peer)
        try await trust.verifyPeer(peer, certificatePin: nil)
        try await channel.send(.challenge(nonce: nonce, peer: identity.peer,
                                          signature: identity.sign(transcript.message(.macChallenge))))
        guard case let .proof(signature) = try await channel.receive() else { throw PairingError.invalidMessage }
        try peer.verify(signature, message: transcript.message(.mobileProof))
        try Task.checkCancellation()
        try await claim()

        guard await approve(PairingReview(peer: peer, code: transcript.comparisonCode)) else {
            try await channel.send(.rejected)
            throw PairingError.rejected
        }
        try Task.checkCancellation()
        try await channel.send(.approval(signature: identity.sign(transcript.message(.macApproval))))
        guard case let .confirmation(signature) = try await channel.receive()
        else { throw PairingError.invalidMessage }
        try peer.verify(signature, message: transcript.message(.mobileConfirmation))
        try Task.checkCancellation()
        try invitation.validate()
        try await trust.saveVerified(peer, certificatePin: nil)
        try await channel.send(.acknowledgement(signature: identity.sign(transcript.message(.macAcknowledgement))))
        guard case let .receipt(signature) = try await channel.receive() else { throw PairingError.invalidMessage }
        try peer.verify(signature, message: transcript.message(.mobileReceipt))
        return peer
    }
}
