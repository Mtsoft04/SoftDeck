import Foundation
import SoftDeckModels

public protocol ConnectionStateProviding: Sendable {
    var connectionStatus: ConnectionStatus { get async }
}

public protocol MessageTransport: ConnectionStateProviding {
    func connect() async throws
    func send(_ message: Data) async throws
    func receive() async throws -> Data
    func disconnect() async
}

public enum TransportError: String, Error, Equatable, Sendable {
    case disconnected = "transport.disconnected"
    case invalidFrame = "transport.invalid_frame"
    case frameTooLarge = "transport.frame_too_large"
    case queueFull = "transport.queue_full"
    case concurrentReceive = "transport.concurrent_receive"
}

public struct OfflineConnection: ConnectionStateProviding {
    public init() {}

    public var connectionStatus: ConnectionStatus {
        .disconnected
    }
}

public enum TransportState: Equatable, Sendable {
    case disconnected
    case connected
}

public protocol TransportConnection: Sendable {
    var state: TransportState { get async }
    func connect() async throws
    func disconnect() async
    func send(_ message: Data) async throws
    func receive() async throws -> Data
    func observeState() async -> TransportObservation
}

public final class TransportObservation: Sendable {
    public let states: AsyncStream<TransportState>
    private let continuation: AsyncStream<TransportState>.Continuation

    public init(states: AsyncStream<TransportState>, continuation: AsyncStream<TransportState>.Continuation) {
        self.states = states
        self.continuation = continuation
    }

    public func cancel() {
        continuation.finish()
    }

    deinit { continuation.finish() }
}
