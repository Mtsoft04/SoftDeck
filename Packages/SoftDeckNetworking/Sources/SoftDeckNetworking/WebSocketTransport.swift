import Foundation
import Network
import SoftDeckSecurity

protocol ControlWire: Sendable {
    func send(_ data: Data) async throws
    func receive() async throws -> Data
    func ping() async throws -> Duration
    func abort()
}

enum ControlWebSocket {
    static let subprotocol = "softdeck-control.v1"
    static let alpn = "http/1.1"
    static let exporterLabel = "EXPORTER-SoftDeck-Control-v1"

    static func stack(_ parameters: NWParameters, server: Bool) -> NWParameters {
        let socket = NWProtocolWebSocket.Options(.version13)
        socket.maximumMessageSize = ControlLimits.messageBytes
        socket.autoReplyPing = true
        if server {
            socket.setClientRequestHandler(DispatchQueue(label: "softdeck.control.upgrade")) { offers, _ in
                .init(status: offers.contains(subprotocol) ? .accept : .reject,
                      subprotocol: offers.contains(subprotocol) ? subprotocol : nil)
            }
        } else {
            socket.setSubprotocols([subprotocol])
        }
        parameters.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        return parameters
    }
}

final class WebSocketTransport: ControlWire {
    private enum Opening: Sendable {
        case connection(NWConnection.State)
        case pinRejected
    }

    private let connection: NWConnection
    private let client: Bool
    private let opening: AsyncStream<Opening>
    private let updates: AsyncStream<Opening>.Continuation
    private let queue = DispatchQueue(label: "softdeck.control.socket")

    private init(
        connection: NWConnection, client: Bool, opening: AsyncStream<Opening>,
        updates: AsyncStream<Opening>.Continuation
    ) {
        self.connection = connection
        self.client = client
        self.opening = opening
        self.updates = updates
    }

    convenience init(incoming connection: NWConnection) {
        let events = AsyncStream<Opening>.makeStream(bufferingPolicy: .bufferingNewest(8))
        self.init(connection: connection, client: false, opening: events.stream, updates: events.continuation)
    }

    static func makeClient(endpoint: NWEndpoint, pin: Data) throws -> WebSocketTransport {
        guard case let .url(url) = endpoint, url.scheme == "wss", url.user == nil, url.password == nil else {
            throw ControlFailure.protocolMismatch
        }
        guard pin.count == 32 else { throw ControlFailure.tlsVerificationFailed }
        let events = AsyncStream<Opening>.makeStream(bufferingPolicy: .bufferingNewest(8))
        let tls = PairingTLSChannel.pinnedOptions(pin: pin, alpn: ControlWebSocket.alpn) {
            events.continuation.yield(.pinRejected)
        }
        let parameters = ControlWebSocket.stack(NWParameters(tls: tls), server: false)
        let connection = NWConnection(to: endpoint, using: parameters)
        return WebSocketTransport(
            connection: connection, client: true, opening: events.stream, updates: events.continuation
        )
    }

    func open() async throws -> Data {
        connection.stateUpdateHandler = { [updates] state in updates.yield(.connection(state)) }
        defer {
            connection.stateUpdateHandler = nil
            updates.finish()
        }
        connection.start(queue: queue)
        for await item in opening {
            switch item {
            case .pinRejected, .connection(.failed(.tls)), .connection(.waiting(.tls)):
                throw ControlFailure.tlsVerificationFailed
            case .connection(.waiting(.dns(-65570))):
                throw ControlFailure.networkUnavailable
            case .connection(.failed), .connection(.waiting(.posix)):
                throw ControlFailure.connectionRefused
            case .connection(.cancelled):
                throw ControlFailure.sessionClosed
            case .connection(.ready):
                return try channelBinding()
            default:
                break
            }
        }
        throw CancellationError()
    }

    private func channelBinding() throws -> Data {
        if client {
            let meta = connection.metadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            guard meta?.selectedSubprotocol == ControlWebSocket.subprotocol else {
                throw ControlFailure.protocolMismatch
            }
        }
        do {
            return try PairingTLSChannel.exporter(connection, alpn: ControlWebSocket.alpn,
                                                  label: ControlWebSocket.exporterLabel)
        } catch {
            throw ControlFailure.tlsVerificationFailed
        }
    }

    func send(_ data: Data) async throws {
        guard (1 ... ControlLimits.messageBytes).contains(data.count) else { throw ControlFailure.messageTooLarge }
        try await frame(data, metadata: NWProtocolWebSocket.Metadata(opcode: .text))
    }

    func receive() async throws -> Data {
        // Network.framework can surface control messages even when automatic Pong replies are enabled.
        for _ in 0 ..< 32 {
            if let bytes = try await receiveFrame() {
                return bytes
            }
        }
        throw ControlFailure.rateLimited
    }

    private func receiveFrame() async throws -> Data? {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { result in
                connection.receiveMessage { bytes, context, complete, error in
                    guard error == nil, complete, let context,
                          let meta = context.protocolMetadata.first(where: { $0 is NWProtocolWebSocket.Metadata })
                          as? NWProtocolWebSocket.Metadata
                    else {
                        result.resume(throwing: ControlFailure.sessionClosed)
                        return
                    }
                    switch meta.opcode {
                    case .close: result.resume(throwing: ControlFailure.sessionClosed)
                    case .ping, .pong: result.resume(returning: nil)
                    case .text, .binary:
                        guard let bytes, (1 ... ControlLimits.messageBytes).contains(bytes.count) else {
                            result.resume(throwing: ControlFailure.messageTooLarge)
                            return
                        }
                        result.resume(returning: bytes)
                    default: result.resume(throwing: ControlFailure.invalidMessage)
                    }
                }
            }
        } onCancel: { abort() }
    }

    func ping() async throws -> Duration {
        let replies = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
        metadata.setPongHandler(queue) { error in
            replies.continuation.yield(error == nil)
            replies.continuation.finish()
        }
        let clock = ContinuousClock()
        let sent = clock.now
        try await frame(Data(UUID().uuidString.utf8), metadata: metadata)
        for await success in replies.stream {
            guard success else { throw ControlFailure.sessionClosed }
            return sent.duration(to: clock.now)
        }
        throw CancellationError()
    }

    func close() async {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .close)
        metadata.closeCode = .protocolCode(.normalClosure)
        defer { abort() }
        try? await ControlDeadline.run(.seconds(2), failure: .connectionTimeout, onTimeout: abort) {
            try await self.frame(Data(), metadata: metadata)
        }
    }

    func abort() {
        connection.forceCancel()
    }

    private func frame(_ bytes: Data, metadata: NWProtocolWebSocket.Metadata) async throws {
        let context = NWConnection.ContentContext(identifier: "control.frame", metadata: [metadata])
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (result: CheckedContinuation<Void, any Error>) in
                connection.send(content: bytes, contentContext: context, isComplete: true,
                                completion: .contentProcessed { error in
                                    if error == nil {
                                        result.resume()
                                    } else {
                                        result.resume(throwing: ControlFailure.sessionClosed)
                                    }
                                })
            }
        } onCancel: { abort() }
    }
}

enum ControlDeadline {
    static func run<Value: Sendable>(
        _ duration: Duration, failure: ControlFailure, onTimeout: @escaping @Sendable () -> Void = {},
        operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask(operation: operation)
            group.addTask {
                try await Task.sleep(for: duration)
                // Cancel the competing task in the parent before returning its timeout.
                throw failure
            }
            defer { group.cancelAll() }
            do {
                guard let result = try await group.next() else { throw ControlFailure.sessionClosed }
                return result
            } catch let error as ControlFailure where error == failure {
                onTimeout()
                throw error
            }
        }
    }
}
