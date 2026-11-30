import Foundation
import SoftDeckModels

public enum LocalActionFailure: String, Codable, Error, Sendable {
    case stopped, queueFull, duplicate, timedOut, unavailable, rejected
}

public struct LocalActionRecord: Codable, Sendable, Identifiable {
    public let id: RequestID
    public let action: ActionTypeID
    public let status: ActionExecutionStatus
    public let finishedAt: Date
    public let failure: LocalActionFailure?
}

/// Serializes operator-initiated actions. The caller owns validation and the local UI authorization.
public actor LocalActionDispatcher {
    public typealias Operation = @Sendable () async throws -> Void

    private struct Waiting {
        let id: RequestID
        let signal: AsyncStream<Bool>.Continuation
    }

    private let timeout: Duration
    private let capacity: Int
    private var enabled = true
    private var waiting: [Waiting] = []
    private var current: RequestID?
    private var worker: Task<Void, any Error>?
    private var recent: [RequestID] = []
    public private(set) var history: [LocalActionRecord]

    public init(timeout: Duration = .seconds(10), capacity: Int = 4, history: [LocalActionRecord] = []) {
        self.history = Array(history.prefix(64))
        self.timeout = min(max(timeout, .zero), .seconds(30))
        self.capacity = min(max(capacity, 1), 8)
    }

    public var pendingCount: Int {
        waiting.count + (current == nil ? 0 : 1)
    }

    public func run(
        _ id: RequestID, action: ActionTypeID, preserveOperationError: Bool = false,
        operation: @escaping Operation
    ) async throws {
        try Task.checkCancellation()
        guard enabled else { throw LocalActionFailure.stopped }
        guard current != id, !waiting.contains(where: { $0.id == id }), !recent.contains(id) else {
            throw LocalActionFailure.duplicate
        }
        guard pendingCount < capacity else { throw LocalActionFailure.queueFull }
        recent.append(id)
        if recent.count > 128 {
            recent.removeFirst()
        }

        let ready = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
        if current == nil {
            current = id
            ready.continuation.yield(true)
            ready.continuation.finish()
        } else {
            waiting.append(Waiting(id: id, signal: ready.continuation))
        }
        try await withTaskCancellationHandler {
            defer { release(id) }
            do {
                var iterator = ready.stream.makeAsyncIterator()
                let admitted = await iterator.next()
                try Task.checkCancellation()
                guard enabled, admitted == true, current == id else { throw LocalActionFailure.stopped }
                try await invoke(operation)
                record(id, action: action, status: .succeeded)
            } catch is CancellationError {
                record(id, action: action, status: .cancelled)
                throw CancellationError()
            } catch {
                let failure = (error as? LocalActionFailure) ?? .rejected
                record(id, action: action, status: .failed, failure: failure)
                if preserveOperationError { throw error }
                throw failure
            }
        } onCancel: {
            ready.continuation.finish()
        }
    }

    public func stop() {
        enabled = false
        waiting.forEach { $0.signal.finish() }
        waiting.removeAll()
        worker?.cancel()
    }

    public func clearHistory() {
        history.removeAll()
    }

    public func resume() {
        enabled = true
    }

    private func invoke(_ operation: @escaping Operation) async throws {
        let timeout = timeout
        let job = Task {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    try Task.checkCancellation()
                    try await operation()
                }
                group.addTask {
                    try await Task.sleep(for: timeout)
                    throw LocalActionFailure.timedOut
                }
                defer { group.cancelAll() }
                _ = try await group.next()
                try Task.checkCancellation()
            }
        }
        worker = job
        try await withTaskCancellationHandler {
            try await job.value
        } onCancel: {
            job.cancel()
        }
    }

    private func release(_ id: RequestID) {
        if current != id {
            waiting.removeAll { $0.id == id }
            return
        }
        worker = nil
        current = nil
        guard enabled, !waiting.isEmpty else { return }
        let next = waiting.removeFirst()
        current = next.id
        next.signal.yield(true)
        next.signal.finish()
    }

    private func record(
        _ id: RequestID, action: ActionTypeID, status: ActionExecutionStatus, failure: LocalActionFailure? = nil
    ) {
        history.insert(.init(id: id, action: action, status: status, finishedAt: .now, failure: failure), at: 0)
        if history.count > 64 {
            history.removeLast()
        }
    }
}
