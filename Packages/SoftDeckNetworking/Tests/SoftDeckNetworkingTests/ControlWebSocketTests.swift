import Foundation
import Network
import SoftDeckModels
@testable import SoftDeckNetworking
import SoftDeckSecurity
import Testing

#if os(macOS)
    @available(macOS 15, *)
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SOFTDECK_TEST_TLS_IDENTITY"] != nil))
    func nativeWebSocketAuthenticatesSynchronizesAndCorrelates() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["SOFTDECK_TEST_TLS_IDENTITY"])
        let identity = try importTestIdentity(path)
        let fixture = try await PairingFixture()
        try await fixture.mobileTrust.saveVerified(fixture.mac.peer, certificatePin: identity.pin)
        try await fixture.macTrust.saveVerified(fixture.mobile.peer, certificatePin: nil)
        let expected = try #require(await fixture.mobileTrust.trustedPeer(fixture.mac.peer.id))
        let listener = try listen(identity)
        defer { listener.listener.cancel() }
        let endpoint = try await listener.endpoint()
        let connected = AsyncStream<ControlRequests>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let sockets = AsyncStream<WebSocketTransport>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let sharing = FixtureApplicationSharing()
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                do {
                    try await serveControlTest(listener.sockets, fixture: fixture, transport: sockets.continuation,
                                               sharing: sharing)
                } catch {
                    Issue.record("Server: \(error)")
                    connected.continuation.finish()
                    throw error
                }
            }
            group.addTask {
                do {
                    try await ControlClient().run(
                        endpoint: endpoint, expected: expected, local: fixture.mobile, trust: fixture.mobileTrust
                    ) { update in
                        if case let .connected(session, revision, requests) = update {
                            #expect(session.deviceID == fixture.mac.peer.id)
                            #expect(revision.snapshot.name == "Fixture Agent")
                            #expect(revision.snapshot.activeApplication == nil)
                            connected.continuation.yield(requests)
                        }
                    }
                } catch ControlFailure.sessionClosed {
                    connected.continuation.finish()
                } catch {
                    Issue.record("Client: \(error)")
                    connected.continuation.finish()
                    throw error
                }
            }
            defer { group.cancelAll() }
            try await ControlDeadline.run(.seconds(15), failure: .connectionTimeout) {
                try await verifyAuthenticatedConnection(connected.stream, sockets: sockets.stream, sharing: sharing)
            }
            while try await group.next() != nil {}
        }
    }

    private func verifyAuthenticatedConnection(
        _ connected: AsyncStream<ControlRequests>, sockets: AsyncStream<WebSocketTransport>,
        sharing: FixtureApplicationSharing
    ) async throws {
        var iterator = connected.makeAsyncIterator()
        let requests = try #require(await iterator.next())
        #expect(try await requests.request(.deviceInfo) == .status("Fixture Agent"))
        await #expect(throws: ControlFailure.unauthorized) { try await requests.request(.applications) }
        await #expect(throws: ControlFailure.unauthorized) { try await requests.request(.studioDeck) }
        await sharing.set(true)
        await #expect(throws: ControlFailure.unauthorized) { try await requests.request(.studioDeck) }
        await sharing.setStudio(true)
        if case let .studioDeck(deck) = try await requests.request(.studioDeck) {
            #expect(deck.revision == 3)
            #expect(deck.document == Data("fixture-deck".utf8))
        } else {
            Issue.record("Expected an authorized Studio deck")
        }
        await sharing.setStudio(false)
        await #expect(throws: ControlFailure.unauthorized) { try await requests.request(.studioDeck) }
        if case let .snapshot(value) = try await requests.request(.snapshot) {
            #expect(value.snapshot.activeApplication == "com.apple.finder")
            #expect(value.withoutApplicationContext.snapshot.activeApplication == nil)
        } else {
            Issue.record("Expected an authenticated snapshot")
        }
        await sharing.set(false)
        if case let .snapshot(value) = try await requests.request(.snapshot) {
            #expect(value.snapshot.activeApplication == nil)
        } else {
            Issue.record("Expected a snapshot with sharing disabled")
        }
        var transports = sockets.makeAsyncIterator()
        let socket = try #require(await transports.next())
        let timing = try await ControlDeadline.run(.seconds(5), failure: .requestTimeout, operation: socket.ping)
        #expect(timing >= .zero)
        try await requests.executeAudio(.mute)
        #expect(try await requests.request(.disconnect) == .success)
    }

    @available(macOS 15, *)
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SOFTDECK_TEST_TLS_IDENTITY"] != nil))
    func nativeWebSocketRejectsWrongPinBeforeApplicationMessages() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["SOFTDECK_TEST_TLS_IDENTITY"])
        let listener = try listen(importTestIdentity(path))
        defer { listener.listener.cancel() }
        let endpoint = try await listener.endpoint()
        let client = try WebSocketTransport.makeClient(endpoint: endpoint, pin: Data(repeating: 0, count: 32))
        defer { client.abort() }
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                var sockets = listener.sockets.makeAsyncIterator()
                guard let connection = await sockets.next() else { return }
                let server = WebSocketTransport(incoming: connection)
                defer { server.abort() }
                _ = try? await ControlDeadline.run(.seconds(3), failure: .connectionTimeout,
                                                   onTimeout: server.abort, operation: server.open)
            }
            await #expect(throws: ControlFailure.tlsVerificationFailed) {
                try await ControlDeadline.run(.seconds(3), failure: .connectionTimeout,
                                              onTimeout: client.abort, operation: client.open)
            }
            group.cancelAll()
        }
    }

    private struct ControlTestListener {
        let listener: NWListener
        let ports: AsyncStream<UInt16>
        let sockets: AsyncStream<NWConnection>

        func endpoint() async throws -> NWEndpoint {
            let port = try await ControlDeadline.run(.seconds(3), failure: .connectionTimeout) {
                var iterator = ports.makeAsyncIterator()
                return try #require(await iterator.next())
            }
            return try .url(#require(URL(string: "wss://127.0.0.1:\(port)/")))
        }
    }

    private func listen(_ identity: PairingServerIdentity) throws -> ControlTestListener {
        let parameters = ControlWebSocket.stack(identity.webSocketTLSParameters.copy(), server: true)
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        let ports = AsyncStream<UInt16>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let sockets = AsyncStream<NWConnection>.makeStream(bufferingPolicy: .bufferingOldest(1))
        listener.stateUpdateHandler = { [weak listener] state in
            switch state {
            case .ready:
                if let port = listener?.port?.rawValue {
                    ports.continuation.yield(port)
                }
                ports.continuation.finish()
            case .failed, .cancelled: ports.continuation.finish()
            default: break
            }
        }
        listener.newConnectionHandler = { incoming in
            guard case .enqueued = sockets.continuation.yield(incoming) else { incoming.cancel(); return }
        }
        listener.start(queue: DispatchQueue(label: "softdeck.control.test"))
        return ControlTestListener(listener: listener, ports: ports.stream, sockets: sockets.stream)
    }

    private func serveControlTest(
        _ sockets: AsyncStream<NWConnection>, fixture: PairingFixture,
        transport: AsyncStream<WebSocketTransport>.Continuation, sharing: FixtureApplicationSharing
    ) async throws {
        var iterator = sockets.makeAsyncIterator()
        let incoming = try #require(await iterator.next())
        let wire = WebSocketTransport(incoming: incoming)
        defer { wire.abort() }
        let binding = try await wire.open()
        let auth = ControlAuthentication(local: fixture.mac, trust: fixture.macTrust, channelBinding: binding)
        let (session, peer) = try await auth.server(wire)
        #expect(session.deviceID == fixture.mobile.peer.id)
        transport.yield(wire)
        transport.finish()
        let runtime = ControlServerRuntime(
            session: session.id, wire: wire, source: { await sharing.resources() },
            executeAudio: { action in
                #expect(action == .mute)
                try await auth.recheck(peer)
            }, studioDeck: {
                try await auth.recheck(peer)
                return try await sharing.studioDeck()
            }
        )
        try await runtime.run { try await auth.recheck(peer) }
    }

    private actor FixtureApplicationSharing {
        private var enabled = false
        private var studioEnabled = false

        func setStudio(_ value: Bool) {
            studioEnabled = value
        }

        func studioDeck() throws -> ControlStudioDeck {
            guard studioEnabled else { throw ControlFailure.unauthorized }
            return try ControlStudioDeck(deck: DeckID(), revision: 3, document: Data("fixture-deck".utf8))
        }

        func set(_ value: Bool) {
            enabled = value
        }

        func resources() -> ControlResources {
            let baseline = controlTestResources()
            let source = baseline.snapshot
            let snapshot = ControlSnapshot(
                name: source.name, appVersion: source.appVersion, lifecycle: source.lifecycle,
                capabilities: source.capabilities, applicationCount: source.applicationCount,
                permissions: source.permissions, activeApplication: enabled ? "com.apple.finder" : nil
            )
            return ControlResources(snapshot: snapshot, applications: baseline.applications)
        }
    }
#endif
