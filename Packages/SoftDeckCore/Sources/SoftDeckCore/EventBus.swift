import Foundation
import SoftDeckModels

public final class EventSubscription: Sendable {
    public let stream: AsyncStream<EventRecord>
    private let continuation: AsyncStream<EventRecord>.Continuation

    init(stream: AsyncStream<EventRecord>, continuation: AsyncStream<EventRecord>.Continuation) {
        self.stream = stream
        self.continuation = continuation
    }

    public func cancel() {
        continuation.finish()
    }

    deinit {
        continuation.finish()
    }
}

public actor EventBus: EventPublishing {
    private let clock: ApplicationClock
    private let identifiers: IdentifierGenerator
    private let bufferCapacity: Int
    private var subscribers: [UUID: AsyncStream<EventRecord>.Continuation] = [:]

    var activeSubscriberCount: Int {
        subscribers.count
    }

    public init(clock: ApplicationClock, identifiers: IdentifierGenerator, bufferCapacity: Int = 32) {
        self.clock = clock
        self.identifiers = identifiers
        self.bufferCapacity = min(max(bufferCapacity, 1), 256)
    }

    public func subscribe() -> EventSubscription {
        let id = UUID()
        let channel = AsyncStream.makeStream(of: EventRecord.self, bufferingPolicy: .bufferingNewest(bufferCapacity))
        channel.continuation.onTermination = { [weak self] _ in
            // AsyncStream termination is a synchronous callback. The cleanup task owns no subscriber.
            Task { await self?.unsubscribe(id) }
        }
        subscribers[id] = channel.continuation
        return EventSubscription(stream: channel.stream, continuation: channel.continuation)
    }

    public func publish(_ event: DomainEvent) {
        guard !subscribers.isEmpty else { return }
        let record = EventRecord(id: identifiers.next(), timestamp: clock.now(), event: event)
        var terminated: [UUID] = []
        for (id, subscriber) in subscribers {
            if case .terminated = subscriber.yield(record) {
                terminated.append(id)
            }
        }
        for id in terminated {
            subscribers.removeValue(forKey: id)
        }
    }

    private func unsubscribe(_ id: UUID) {
        subscribers.removeValue(forKey: id)
    }

    deinit {
        for subscriber in subscribers.values {
            subscriber.finish()
        }
    }
}
