#if os(macOS)
    import Foundation
    import Network
    import SoftDeckModels
    import SoftDeckSecurity

    public enum ControlServerUpdate: Sendable {
        case ready(UInt16)
        case sessions([ControlSessionSummary], pending: Int)
    }

    public struct ControlServer: Sendable {
        public typealias TrustCheck = @Sendable () async throws -> Void
        public struct AudioSession: Sendable {
            public let session: AuthenticatedSession
            public let checkTrust: TrustCheck
        }

        public typealias ResourceHandler = @Sendable (AudioSession, ResourceBinding) async throws -> Void
        public typealias AudioHandler = @Sendable (AudioSession, ControlAudioAction) async throws -> Void

        public struct Configuration: Sendable {
            let serverIdentity: PairingServerIdentity
            let local: LocalPairingIdentity
            let trust: PairingTrustStore
            let resources: ControlResourceSource
            let audio: AudioHandler?
            let resource: ResourceHandler?
            let resourceList: (@Sendable (AuthenticatedSession) async throws -> [ResourceSummary])?
            let studioDeck: (@Sendable (AuthenticatedSession) async throws -> ControlStudioDeck)?
            let sessionResources: (@Sendable (AuthenticatedSession) async -> ControlResources)?

            public init(
                serverIdentity: PairingServerIdentity, local: LocalPairingIdentity,
                trust: PairingTrustStore, audio: AudioHandler? = nil, resource: ResourceHandler? = nil,
                resourceList: (@Sendable (AuthenticatedSession) async throws -> [ResourceSummary])? = nil,
                studioDeck: (@Sendable (AuthenticatedSession) async throws -> ControlStudioDeck)? = nil,
                sessionResources: (@Sendable (AuthenticatedSession) async -> ControlResources)? = nil,
                resources: @escaping ControlResourceSource
            ) {
                self.serverIdentity = serverIdentity
                self.local = local
                self.trust = trust
                self.resources = resources
                self.audio = audio
                self.resource = resource
                self.resourceList = resourceList
                self.studioDeck = studioDeck
                self.sessionResources = sessionResources
            }
        }

        private enum ListenerEvent: Sendable {
            case ready(UInt16)
            case client(NWConnection)
        }

        let configuration: Configuration
        public let sessions: ControlSessions

        public init(configuration: Configuration, sessions: ControlSessions) {
            self.configuration = configuration
            self.sessions = sessions
        }

        public func run(update: @escaping @Sendable (ControlServerUpdate) async -> Void) async throws {
            let tls = configuration.serverIdentity.webSocketTLSParameters.copy()
            let params = ControlWebSocket.stack(tls, server: true)
            let listener = try NWListener(using: params)
            let name = ControlDiscovery.serviceName(for: configuration.local.peer.id)
            listener.service = .init(name: name, type: ControlDiscovery.serviceType, domain: "local.",
                                     txtRecord: NWTXTRecord(["pv": "1", "tls": "1"]))
            let events = observe(listener)
            defer { listener.cancel() }
            try await withTaskCancellationHandler {
                try await accept(events, update: update)
            } onCancel: { listener.cancel() }
        }

        private func observe(_ listener: NWListener) -> AsyncThrowingStream<ListenerEvent, any Error> {
            AsyncThrowingStream(bufferingPolicy: .bufferingOldest(8)) { sink in
                listener.newConnectionHandler = { incoming in
                    guard case .enqueued = sink.yield(.client(incoming)) else {
                        incoming.cancel()
                        return
                    }
                }
                listener.stateUpdateHandler = { [weak listener] state in
                    switch state {
                    case .ready:
                        if let port = listener?.port?.rawValue {
                            sink.yield(.ready(port))
                        }
                    case .failed, .waiting(.dns(-65570)): sink.finish(throwing: ControlFailure.networkUnavailable)
                    case .cancelled: sink.finish()
                    default: break
                    }
                }
                listener.serviceRegistrationUpdateHandler = { change in
                    if case .remove = change {
                        sink.finish(throwing: ControlFailure.networkUnavailable)
                    }
                }
                sink.onTermination = { _ in listener.cancel() }
                listener.start(queue: DispatchQueue(label: "softdeck.control.listener"))
            }
        }

        private func accept(
            _ events: AsyncThrowingStream<ListenerEvent, any Error>,
            update: @escaping @Sendable (ControlServerUpdate) async -> Void
        ) async throws {
            try await withThrowingTaskGroup(of: Void.self) { group in
                defer { group.cancelAll() }
                for try await event in events {
                    switch event {
                    case let .ready(port): await update(.ready(port))
                    case let .client(connection):
                        guard let slot = await sessions.reserve() else {
                            connection.cancel()
                            continue
                        }
                        group.addTask { await serve(connection, slot: slot, update: update) }
                        await publish(update)
                    }
                }
            }
        }

        private func serve(
            _ connection: NWConnection, slot: UUID, update: @escaping @Sendable (ControlServerUpdate) async -> Void
        ) async {
            let wire = WebSocketTransport(incoming: connection)
            await withTaskCancellationHandler {
                do {
                    try await openSession(wire, slot: slot, update: update)
                } catch {
                    // Unauthenticated callers receive closure only.
                }
                wire.abort()
                await sessions.remove(slot)
                await publish(update)
            } onCancel: { wire.abort() }
        }

        private func openSession(
            _ wire: WebSocketTransport, slot: UUID, update: @escaping @Sendable (ControlServerUpdate) async -> Void
        ) async throws {
            let exporter = try await ControlDeadline.run(.seconds(8), failure: .connectionTimeout,
                                                         onTimeout: wire.abort, operation: wire.open)
            let auth = ControlAuthentication(local: configuration.local, trust: configuration.trust,
                                             channelBinding: exporter)
            let (session, peer) = try await ControlDeadline.run(.seconds(5), failure: .authenticationTimeout,
                                                                onTimeout: wire.abort) { try await auth.server(wire) }
            try Task.checkCancellation()
            try await sessions.authenticate(slot, session: session, name: peer.name, cancel: wire.abort)
            try await auth.recheck(peer)
            await publish(update)
            let check: TrustCheck = { try await auth.recheck(peer) }
            let audio = audioHandler(for: session, check: check)
            let resource: (@Sendable (ResourceBinding) async throws -> Void)?
            if let handler = configuration.resource {
                let context = AudioSession(session: session, checkTrust: check)
                resource = { binding in
                    try await check()
                    try await handler(context, binding)
                }
            } else {
                resource = nil
            }
            let list: (@Sendable () async throws -> [ResourceSummary])?
            if let handler = configuration.resourceList {
                list = {
                    try await check()
                    let resources = try await handler(session)
                    try await check()
                    return resources
                }
            } else {
                list = nil
            }
            let runtime = ControlServerRuntime(session: session.id, wire: wire, source: {
                if let source = configuration.sessionResources {
                    return await source(session)
                }
                return await configuration.resources()
            }, executeAudio: audio, studioDeck: studioHandler(for: session, check: check),
                openResource: resource, resourceList: list)
            try await runtime.run(checkTrust: check) {
                await sessions.reportActivity(slot)
            } heartbeat: { timing in
                await sessions.reportHeartbeat(slot, latency: timing)
                await publish(update)
            }
        }

        private func studioHandler(
            for session: AuthenticatedSession, check: @escaping TrustCheck
        ) -> (@Sendable () async throws -> ControlStudioDeck)? {
            guard let handler = configuration.studioDeck else { return nil }
            return {
                try await check()
                let result = try await handler(session)
                try await check()
                return result
            }
        }

        private func audioHandler(
            for session: AuthenticatedSession, check: @escaping TrustCheck
        ) -> (@Sendable (ControlAudioAction) async throws -> Void)? {
            guard let handler = configuration.audio else { return nil }
            let context = AudioSession(session: session, checkTrust: check)
            return { action in try await handler(context, action) }
        }

        private func publish(_ update: @Sendable (ControlServerUpdate) async -> Void) async {
            await update(.sessions(sessions.sessions, pending: sessions.pendingCount))
        }
    }

    struct ControlServerRuntime {
        let router: ControlRouter
        let wire: WebSocketTransport
        let output: ControlOutput

        init(
            session: SessionID, wire: WebSocketTransport, source: @escaping ControlResourceSource,
            executeAudio: (@Sendable (ControlAudioAction) async throws -> Void)? = nil,
            studioDeck: (@Sendable () async throws -> ControlStudioDeck)? = nil,
            openResource: (@Sendable (ResourceBinding) async throws -> Void)? = nil,
            resourceList: (@Sendable () async throws -> [ResourceSummary])? = nil
        ) {
            self.wire = wire
            router = ControlRouter(session: session, source: source, executeAudio: executeAudio, studioDeck: studioDeck,
                                   openResource: openResource, resourceList: resourceList)
            output = ControlOutput(wire: wire)
        }

        func run(
            checkTrust: @escaping @Sendable () async throws -> Void,
            activity: @escaping @Sendable () async -> Void = {},
            heartbeat: @escaping @Sendable (Duration?) async -> Void = { _ in }
        ) async throws {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { try await receive(checkTrust: checkTrust, activity: activity) }
                group.addTask { try await distribute(checkTrust: checkTrust) }
                group.addTask { try await ControlHeartbeat().monitor(wire, report: heartbeat) }
                defer {
                    wire.abort()
                    group.cancelAll()
                }
                _ = try await group.next()
            }
        }

        private func receive(
            checkTrust: @Sendable () async throws -> Void, activity: @Sendable () async -> Void
        ) async throws {
            while !Task.isCancelled {
                let request = try await ControlEnvelope.decode(wire.receive())
                try await checkTrust()
                let (response, closes) = try await router.reply(to: request)
                try await checkTrust()
                try await output.send(response)
                await activity()
                if closes {
                    await wire.close()
                    return
                }
            }
            throw CancellationError()
        }

        private func distribute(checkTrust: @Sendable () async throws -> Void) async throws {
            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(3))
                try await checkTrust()
                if let event = try await router.event() {
                    try await checkTrust()
                    try await output.send(event)
                }
            }
            throw CancellationError()
        }
    }
#endif
