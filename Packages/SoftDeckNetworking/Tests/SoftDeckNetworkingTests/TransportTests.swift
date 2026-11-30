import Foundation
import SoftDeckNetworking
import Testing

@Test func memoryTransportHasBoundedFIFOAndObservableState() async throws {
    let (left, right) = InMemoryTransport.pair(queueCapacity: 2)
    let observation = await left.observeState()
    var iterator = observation.states.makeAsyncIterator()
    #expect(await iterator.next() == .disconnected)
    try await left.connect()
    try await right.connect()
    #expect(await iterator.next() == .connected)
    try await left.send(Data([1]))
    try await left.send(Data([2]))
    await #expect(throws: TransportError.queueFull) { try await left.send(Data([3])) }
    #expect(try await right.receive() == Data([1]))
    #expect(try await right.receive() == Data([2]))
    await left.disconnect()
    #expect(await iterator.next() == .disconnected)
    await #expect(throws: TransportError.disconnected) { try await right.receive() }
    observation.cancel()
    #expect(await iterator.next() == nil)
}

@Test func cancellationDoesNotConsumeLaterMessages() async throws {
    let (left, right) = InMemoryTransport.pair()
    try await left.connect()
    try await right.connect()
    let receiver = Task { try await right.receive() }
    receiver.cancel()
    await #expect(throws: CancellationError.self) { try await receiver.value }
    try await left.send(Data([42]))
    #expect(try await right.receive() == Data([42]))
}
