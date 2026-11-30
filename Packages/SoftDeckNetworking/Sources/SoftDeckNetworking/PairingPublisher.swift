import Foundation
import Network
import Security
import SoftDeckSecurity

actor PairingAdmission {
    private var active = 0
    private var attempts = 0
    private var byHost: [String: Int] = [:]
    private var consumed = false

    func reserve(host: String) -> Bool {
        guard !consumed, active < PairingLimits.connections, attempts < PairingLimits.requestBudget,
              byHost[host, default: 0] < PairingLimits.perHostBudget
        else { return false }
        active += 1
        attempts += 1
        byHost[host, default: 0] += 1
        return true
    }

    func release() {
        active = max(0, active - 1)
    }

    func claim(_ invitation: PairingInvitation) throws {
        try Task.checkCancellation()
        try invitation.validate()
        guard !consumed else { throw PairingError.invalidInvitation }
        consumed = true
    }
}

#if os(macOS)
    public enum PairingPublisherEvent: Sendable {
        case ready(PairingInvitation, port: UInt16)
        case paired
        case failed(PairingError)
    }

    public struct PairingPublisher: Sendable {
        private enum ListenerEvent: Sendable {
            case registered(String, UInt16)
            case failure(PairingError)
            case connection(NWConnection)
        }

        public struct Configuration: Sendable {
            let server: PairingServerIdentity
            let identity: LocalPairingIdentity
            let trust: PairingTrustStore
            let seconds: Int
            let agentVersion: String

            public init(
                server: PairingServerIdentity, identity: LocalPairingIdentity, trust: PairingTrustStore,
                seconds: Int, agentVersion: String
            ) {
                self.server = server
                self.identity = identity
                self.trust = trust
                self.seconds = seconds
                self.agentVersion = agentVersion
            }
        }

        private struct Callbacks {
            let notify: @Sendable (PairingPublisherEvent) async -> Void
            let approve: PairingApproval
        }

        public init() {}

        public func publish(
            _ configuration: Configuration, notify: @escaping @Sendable (PairingPublisherEvent) async -> Void,
            approve: @escaping PairingApproval
        ) async throws {
            let seconds = configuration.seconds
            let callbacks = Callbacks(notify: notify, approve: approve)
            guard (30 ... 180).contains(seconds) else { throw PairingError.expired }
            let listener = try makeListener(server: configuration.server, agentVersion: configuration.agentVersion)
            let admission = PairingAdmission()
            let events = listenerEvents(listener)
            let expires = Date().addingTimeInterval(TimeInterval(seconds))
            defer { listener.cancel() }
            try await withTaskCancellationHandler {
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask {
                        try await Task.sleep(for: .seconds(seconds))
                        throw PairingError.expired
                    }
                    group.addTask {
                        try await accept(events, settings: configuration, expires: expires,
                                         admission: admission, callbacks: callbacks)
                    }
                    defer {
                        listener.cancel()
                        group.cancelAll()
                    }
                    _ = try await group.next()
                }
            } onCancel: { listener.cancel() }
        }

        private func makeListener(server: PairingServerIdentity, agentVersion: String) throws -> NWListener {
            let listener = try NWListener(using: server.parameters, on: .any)
            let suffix = UUID().uuidString.prefix(12)
            let record = NWTXTRecord(["pv": "1", "platform": "macos", "available": "1", "app": agentVersion])
            listener.service = NWListener.Service(name: "SoftDeck \(suffix)", type: PairingBonjour.type,
                                                  domain: PairingBonjour.domain, txtRecord: record)
            return listener
        }

        private func listenerEvents(_ listener: NWListener) -> AsyncStream<ListenerEvent> {
            AsyncStream(bufferingPolicy: .bufferingOldest(8)) { stream in
                listener.stateUpdateHandler = { state in
                    switch state {
                    case .waiting(.dns(-65570)), .failed(.dns(-65570)):
                        stream.yield(.failure(.localNetworkUnavailable))
                        stream.finish()
                    case .failed:
                        stream.yield(.failure(.networkUnavailable))
                        stream.finish()
                    case .cancelled: stream.finish()
                    default: break
                    }
                }
                listener.serviceRegistrationUpdateHandler = { [weak listener] change in
                    switch change {
                    case let .add(.service(name, _, _, _)):
                        if let port = listener?.port?.rawValue {
                            stream.yield(.registered(name, port))
                        }
                    case .remove:
                        stream.yield(.failure(.networkUnavailable))
                        stream.finish()
                    default: break
                    }
                }
                listener.newConnectionHandler = { connection in
                    switch stream.yield(.connection(connection)) {
                    case .enqueued: break
                    default: connection.cancel()
                    }
                }
                stream.onTermination = { _ in listener.cancel() }
                listener.start(queue: DispatchQueue(label: "softdeck.pairing.listener"))
            }
        }

        private func accept(
            _ events: AsyncStream<ListenerEvent>, settings: Configuration, expires: Date,
            admission: PairingAdmission, callbacks: Callbacks
        ) async throws {
            var invitation: PairingInvitation?
            try await withThrowingTaskGroup(of: Void.self) { group in
                defer { group.cancelAll() }
                for await event in events {
                    try Task.checkCancellation()
                    switch event {
                    case let .failure(error): throw error
                    case let .registered(name, port):
                        guard invitation == nil else { throw PairingError.networkUnavailable }
                        let issued = try PairingInvitation(pin: settings.server.pin, service: name, expires: expires)
                        invitation = issued
                        await callbacks.notify(.ready(issued, port: port))
                    case let .connection(connection):
                        guard let invitation, await admission.reserve(host: host(of: connection)) else {
                            connection.cancel()
                            continue
                        }
                        group.addTask {
                            await handle(connection, admission: admission, invitation: invitation,
                                         settings: settings, callbacks: callbacks)
                        }
                    }
                }
            }
        }

        private func handle(
            _ connection: NWConnection, admission: PairingAdmission, invitation: PairingInvitation,
            settings: Configuration, callbacks: Callbacks
        ) async {
            let channel = PairingTLSChannel(connection: connection)
            do {
                _ = try await channel.run { exporter in
                    let handshake = PairingHandshake(exporter: exporter, invitation: invitation,
                                                     identity: settings.identity, trust: settings.trust)
                    let claim: @Sendable () async throws -> Void = { try await admission.claim(invitation) }
                    return try await handshake.mac(channel, claim: claim, approve: callbacks.approve)
                }
                await callbacks.notify(.paired)
            } catch let error as PairingError {
                await callbacks.notify(.failed(error))
            } catch is CancellationError {
                // Window shutdown cancels all active connections.
            } catch {
                await callbacks.notify(.failed(.connectionFailed))
            }
            await admission.release()
        }

        private func host(of connection: NWConnection) -> String {
            if case let .hostPort(host, _) = connection.endpoint {
                return String(describing: host)
            }
            return "unknown"
        }
    }
#endif
