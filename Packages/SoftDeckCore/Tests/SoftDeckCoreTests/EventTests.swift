import Foundation
@testable import SoftDeckCore
import SoftDeckModels
import Testing

@Test func eventsUseInjectedIdentityAndBoundedOrderedDelivery() async throws {
    let date = Date(timeIntervalSince1970: 10)
    let uuid = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
    let bus = EventBus(clock: ApplicationClock(now: { date }), identifiers: IdentifierGenerator(generate: { uuid }),
                       bufferCapacity: 2)
    let subscriber = await bus.subscribe()
    let id = ProfileID(uuid)
    await bus.publish(.profileCreated(id))
    await bus.publish(.profileUpdated(id))
    await bus.publish(.profileDeleted(id))

    var iterator = subscriber.stream.makeAsyncIterator()
    #expect(await iterator.next() == EventRecord(id: EventID(uuid), timestamp: date, event: .profileUpdated(id)))
    #expect(await iterator.next()?.event == .profileDeleted(id))
    subscriber.cancel()
    #expect(await iterator.next() == nil)
    await bus.publish(.profileUpdated(id))
    #expect(await bus.activeSubscriberCount == 0)
}

@Test func releasingAnUnconsumedSubscriptionFinishesItsStream() async {
    let bus = EventBus(clock: .system, identifiers: .random)
    var subscriber: EventSubscription? = await bus.subscribe()
    let stream = subscriber?.stream
    #expect(subscriber != nil)
    subscriber = nil
    var iterator = stream?.makeAsyncIterator()
    #expect(await iterator?.next() == nil)
}
