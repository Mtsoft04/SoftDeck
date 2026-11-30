import Foundation
import SoftDeckModels

public struct InMemoryTransport: TransportConnection {
    private let link: MemoryLink
    private let side: LinkSide

    public static func pair(queueCapacity: Int = 16) -> (InMemoryTransport, InMemoryTransport) {
        let link = MemoryLink(queueCapacity: min(max(queueCapacity, 1), 256))
        return (Self(link: link, side: .left), Self(link: link, side: .right))
    }

    public var state: TransportState {
        get async { await link.state(side) }
    }

    public func connect() async throws {
        try await link.connect(side)
    }

    public func disconnect() async {
        await link.disconnect()
    }

    public func send(_ message: Data) async throws {
        try await link.send(message, from: side)
    }

    public func receive() async throws -> Data {
        try await link.receive(side)
    }

    public func observeState() async -> TransportObservation {
        await link.observe(side)
    }
}

public struct OfflineSessionConnector: SessionConnecting {
    public init() {}
    public func openTransport() async throws {
        throw ConnectionFailure.unavailable
    }

    public func authenticateSession() async throws -> AuthenticatedSession {
        throw ConnectionFailure.authenticationFailed
    }

    public func closeTransport() async {}
}

private enum LinkSide: CaseIterable {
    case left, right

    var peer: Self {
        self == .left ? .right : .left
    }
}

private actor MemoryLink {
    private typealias StateContinuation = AsyncStream<TransportState>.Continuation
    private var connected: Set<LinkSide> = []
    private var inboxes: [LinkSide: [Data]] = [:]
    private var receivers: [LinkSide: (UUID, CheckedContinuation<Data, any Error>)] = [:]
    private var observers: [LinkSide: [UUID: StateContinuation]] = [:]
    private let queueCapacity: Int

    init(queueCapacity: Int) {
        self.queueCapacity = queueCapacity
    }

    func state(_ side: LinkSide) -> TransportState {
        connected.contains(side) ? .connected : .disconnected
    }

    func connect(_ side: LinkSide) throws {
        try Task.checkCancellation()
        if connected.insert(side).inserted {
            notify(side)
        }
    }

    func disconnect() {
        let previouslyConnected = connected
        connected.removeAll()
        inboxes.removeAll()
        for (_, receiver) in receivers.values {
            receiver.resume(throwing: TransportError.disconnected)
        }
        receivers.removeAll()
        for side in previouslyConnected {
            notify(side)
        }
    }

    func send(_ message: Data, from side: LinkSide) throws {
        try Task.checkCancellation()
        guard connected.count == LinkSide.allCases.count else { throw TransportError.disconnected }
        guard !message.isEmpty else { throw TransportError.invalidFrame }
        guard message.count <= ProtocolCodec.maximumMessageBytes else { throw TransportError.frameTooLarge }
        let peer = side.peer
        if let (_, receiver) = receivers.removeValue(forKey: peer) {
            receiver.resume(returning: message)
        } else {
            guard inboxes[peer, default: []].count < queueCapacity else { throw TransportError.queueFull }
            inboxes[peer, default: []].append(message)
        }
    }

    func receive(_ side: LinkSide) async throws -> Data {
        try Task.checkCancellation()
        guard connected.contains(side) else { throw TransportError.disconnected }
        guard receivers[side] == nil else { throw TransportError.concurrentReceive }
        if !inboxes[side, default: []].isEmpty {
            return inboxes[side, default: []].removeFirst()
        }

        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    receivers[side] = (id, continuation)
                }
            }
        } onCancel: {
            Task { await self.cancelReceive(side: side, id: id) }
        }
    }

    func observe(_ side: LinkSide) -> TransportObservation {
        let id = UUID()
        let channel = AsyncStream.makeStream(of: TransportState.self, bufferingPolicy: .bufferingNewest(1))
        channel.continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(side: side, id: id) }
        }
        observers[side, default: [:]][id] = channel.continuation
        channel.continuation.yield(state(side))
        return TransportObservation(states: channel.stream, continuation: channel.continuation)
    }

    private func notify(_ side: LinkSide) {
        for observer in observers[side, default: [:]].values {
            observer.yield(state(side))
        }
    }

    private func removeObserver(side: LinkSide, id: UUID) {
        observers[side]?.removeValue(forKey: id)
    }

    private func cancelReceive(side: LinkSide, id: UUID) {
        guard receivers[side]?.0 == id else { return }
        receivers.removeValue(forKey: side)?.1.resume(throwing: CancellationError())
    }
}
