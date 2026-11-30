import Foundation
import Network
import SoftDeckModels
import SoftDeckSecurity

public enum ControlClientUpdate: Sendable {
    case authenticating
    case synchronizing
    case connected(AuthenticatedSession, ControlRevision, ControlRequests)
    case revision(ControlRevision)
    case heartbeat(Duration?)
}

public struct ControlClient: Sendable {
    public init() {}

    public func run(
        endpoint: NWEndpoint, expected: PairedDevice, local: LocalPairingIdentity, trust: PairingTrustStore,
        update: @escaping @Sendable (ControlClientUpdate) async -> Void
    ) async throws {
        guard expected.status == .trusted, let pin = expected.certificatePin
        else { throw ControlFailure.deviceNotTrusted }
        do {
            guard let latest = try await trust.trustedPeer(expected.id),
                  latest.certificatePin == pin, latest.peer.publicKey == expected.peer.publicKey
            else { throw ControlFailure.identityMismatch }
        } catch PairingError.revoked {
            throw ControlFailure.deviceRevoked
        }
        let socket = try WebSocketTransport.makeClient(endpoint: endpoint, pin: pin)
        defer { socket.abort() }
        try await withTaskCancellationHandler {
            let exporter = try await ControlDeadline.run(.seconds(8), failure: .connectionTimeout,
                                                         onTimeout: socket.abort, operation: socket.open)
            await update(.authenticating)
            let authentication = ControlAuthentication(local: local, trust: trust, channelBinding: exporter)
            let session = try await ControlDeadline.run(
                .seconds(5), failure: .authenticationTimeout, onTimeout: socket.abort
            ) {
                try await authentication.client(socket, expected: expected)
            }
            await update(.synchronizing)
            let runtime = ControlClientRuntime(session: session, wire: socket, update: update)
            try await runtime.run {
                try await authentication.recheck(expected)
            }
        } onCancel: { socket.abort() }
    }
}

private actor ControlClientRuntime {
    let session: AuthenticatedSession
    let wire: any ControlWire
    let requests: ControlRequests
    let update: @Sendable (ControlClientUpdate) async -> Void
    private var current: ControlRevision?
    private var subscription: UUID?
    private var pendingRevision: UInt64?
    private var earlyEvent: (UUID, ControlRevision)?

    init(
        session: AuthenticatedSession, wire: any ControlWire,
        update: @escaping @Sendable (ControlClientUpdate) async -> Void
    ) {
        self.session = session
        self.wire = wire
        self.update = update
        requests = ControlRequests(session: session.id, wire: wire)
    }

    func run(checkTrust: @escaping @Sendable () async throws -> Void) async throws {
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { try await self.receive(checkTrust: checkTrust) }
                group.addTask { try await self.synchronize(checkTrust: checkTrust) }
                group.addTask {
                    try await ControlHeartbeat().monitor(self.wire) { timing in
                        await self.update(.heartbeat(timing))
                    }
                }
                defer {
                    wire.abort()
                    group.cancelAll()
                }
                _ = try await group.next()
            }
        } catch {
            await requests.shutdown()
            throw error
        }
        await requests.shutdown()
    }

    private func synchronize(checkTrust: @escaping @Sendable () async throws -> Void) async throws {
        guard case .success = try await requests.request(.ping),
              case let .subscription(id) = try await requests.request(.subscribe)
        else { throw ControlFailure.syncFailed }
        subscription = id
        let initial = try await snapshot()
        try await checkTrust()
        if let earlyEvent {
            guard earlyEvent.0 == id else { throw ControlFailure.unauthorized }
            if earlyEvent.1.revision > initial.revision {
                pendingRevision = earlyEvent.1.revision
            }
        }
        earlyEvent = nil
        current = initial
        await update(.connected(session, initial, requests))
        while !Task.isCancelled {
            try await Task.sleep(for: .seconds(5))
            try await checkTrust()
            if let target = pendingRevision {
                let recovered = try await snapshot()
                try await checkTrust()
                guard recovered.revision >= target, recovered.revision >= (current?.revision ?? 0) else {
                    throw ControlFailure.syncFailed
                }
                current = recovered
                if recovered.revision >= (pendingRevision ?? 0) {
                    pendingRevision = nil
                }
                await update(.revision(recovered))
            }
        }
        throw CancellationError()
    }

    private func snapshot() async throws -> ControlRevision {
        guard case let .snapshot(value) = try await requests.request(.snapshot) else { throw ControlFailure.syncFailed }
        return value
    }

    private func receive(checkTrust: @Sendable () async throws -> Void) async throws {
        while !Task.isCancelled {
            let frame = try await ControlEnvelope.decode(wire.receive())
            try await checkTrust()
            guard frame.session == session.id else { throw ControlFailure.invalidMessage }
            await requests.observeIncomingMessage()
            switch frame.payload {
            case .response:
                try await requests.deliver(frame)
            case let .event(_, id, revision):
                if let subscription, id != subscription {
                    throw ControlFailure.unauthorized
                }
                guard let current else {
                    if revision.revision > (earlyEvent?.1.revision ?? 0) {
                        earlyEvent = (id, revision)
                    }
                    continue
                }
                if revision.revision > current.revision {
                    if revision.follows(current), pendingRevision == nil {
                        self.current = revision
                        await update(.revision(revision))
                    } else {
                        pendingRevision = max(pendingRevision ?? 0, revision.revision)
                    }
                }
            default:
                throw ControlFailure.invalidMessage
            }
        }
        throw CancellationError()
    }
}
