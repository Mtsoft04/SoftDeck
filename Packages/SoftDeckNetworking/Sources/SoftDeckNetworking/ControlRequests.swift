import Foundation
import SoftDeckModels

public struct ControlDiagnostics: Sendable {
    public let pendingRequests: Int
    public let writesInFlight: Int
    public let messagesSent: UInt64
    public let messagesReceived: UInt64
}

public actor ControlRequests {
    private struct Pending {
        let stream: AsyncStream<ControlResult>.Continuation
    }

    private let session: SessionID
    private let wire: any ControlWire
    private var pending: [MessageID: Pending] = [:]
    private var activeWrites = 0
    private var closed = false
    private var messagesSent: UInt64 = 0
    private var messagesReceived: UInt64 = 0

    init(session: SessionID, wire: any ControlWire) {
        self.session = session
        self.wire = wire
    }

    public var count: Int {
        pending.count
    }

    public func diagnostics() -> ControlDiagnostics {
        ControlDiagnostics(pendingRequests: pending.count, writesInFlight: activeWrites,
                           messagesSent: messagesSent, messagesReceived: messagesReceived)
    }

    public func request(
        _ method: ControlMethod, offset: Int? = nil, subscription: UUID? = nil, timeout: Duration = .seconds(8)
    ) async throws -> ControlResult {
        let event = method == .subscribe ? ControlEvent.updated.rawValue : nil
        return try await exchange(.request(method: method.rawValue, offset: offset, subscription: subscription,
                                           event: event), timeout: timeout)
    }

    public func executeAudio(_ action: ControlAudioAction) async throws {
        let payload = ControlPayload.request(method: ControlMethod.actionExecute.rawValue, offset: nil,
                                             subscription: nil, event: nil, audio: action)
        guard try await exchange(payload, timeout: .seconds(12)) == .success else {
            throw ControlFailure.invalidMessage
        }
    }

    public func openResource(_ resource: ResourceBinding) async throws {
        let payload = ControlPayload.request(method: ControlMethod.resourceOpen.rawValue, offset: nil,
                                             subscription: nil, event: nil, resource: resource)
        guard try await exchange(payload, timeout: .seconds(12)) == .success else {
            throw ControlFailure.invalidMessage
        }
    }

    private func exchange(_ body: ControlPayload, timeout: Duration) async throws -> ControlResult {
        try Task.checkCancellation()
        guard !closed else { throw ControlFailure.sessionClosed }
        guard pending.count < ControlLimits.requests, activeWrites < ControlLimits.writes
        else { throw ControlFailure.queueFull }
        let message = ControlEnvelope(body, session: session)
        let reply = AsyncStream<ControlResult>.makeStream(bufferingPolicy: .bufferingOldest(1))
        pending[message.id] = Pending(stream: reply.continuation)
        defer { pending.removeValue(forKey: message.id)?.stream.finish() }
        try await send(message)
        messagesSent &+= 1
        let result = try await ControlDeadline.run(timeout, failure: .requestTimeout) {
            for await value in reply.stream {
                return value
            }
            try Task.checkCancellation()
            throw ControlFailure.sessionClosed
        }
        if case let .failure(error) = result {
            throw error
        }
        return result
    }

    func observeIncomingMessage() {
        messagesReceived &+= 1
    }

    func deliver(_ response: ControlEnvelope) throws {
        guard response.session == session, let correlation = response.correlationID,
              case let .response(value) = response.payload else { throw ControlFailure.invalidMessage }
        // Unknown and duplicate correlations cannot affect any pending operation.
        guard let target = pending.removeValue(forKey: correlation) else { return }
        target.stream.yield(value)
        target.stream.finish()
    }

    func shutdown() {
        closed = true
        for item in pending.values {
            item.stream.finish()
        }
        pending.removeAll()
    }

    private func send(_ message: ControlEnvelope) async throws {
        activeWrites += 1
        defer { activeWrites -= 1 }
        let bytes = try message.encode()
        try await ControlDeadline.run(.seconds(5), failure: .connectionTimeout, onTimeout: wire.abort) { [wire] in
            try await wire.send(bytes)
        }
    }
}

public struct ControlBackoff: Sendable {
    public let maximumRetries: Int

    public init(maximumRetries: Int = 10) {
        self.maximumRetries = min(max(maximumRetries, 0), 10)
    }

    public func delay(attempt: Int, random: Double) -> Duration? {
        guard (0 ..< maximumRetries).contains(attempt), random.isFinite else { return nil }
        let base = min(30, pow(2, Double(attempt)))
        let jitter = 0.8 + 0.4 * min(max(random, 0), 1)
        return .milliseconds(Int(min(30, base * jitter) * 1000))
    }
}

struct ControlHeartbeat: Sendable {
    func monitor(_ wire: any ControlWire, report: @escaping @Sendable (Duration?) async -> Void) async throws {
        var missed = 0
        while !Task.isCancelled {
            try await Task.sleep(for: .seconds(15))
            do {
                let latency = try await ControlDeadline.run(.seconds(5), failure: .requestTimeout) {
                    try await wire.ping()
                }
                missed = 0
                await report(latency)
            } catch ControlFailure.requestTimeout {
                missed += 1
                await report(nil)
                if missed >= 3 {
                    throw ControlFailure.connectionTimeout
                }
            }
        }
        throw CancellationError()
    }
}
