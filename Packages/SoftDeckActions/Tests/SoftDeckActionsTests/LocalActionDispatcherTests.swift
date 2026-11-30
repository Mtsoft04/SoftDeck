import SoftDeckActions
import SoftDeckModels
import Testing

private func actionID() throws -> ActionTypeID {
    try #require(ActionTypeID(rawValue: "softdeck.testing.local"))
}

private struct HeldAction: Sendable {
    let entered = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let release = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))

    func perform() async throws {
        defer { entered.continuation.finish() }
        entered.continuation.yield(true)
        var wait = release.stream.makeAsyncIterator()
        _ = await wait.next()
        try Task.checkCancellation()
    }

    func waitForStart() async -> Bool {
        var ready = entered.stream.makeAsyncIterator()
        return await ready.next() == true
    }
}

@Test func localDispatcherSerializesAndRejectsDuplicatesAndFullAdmission() async throws {
    let dispatcher = LocalActionDispatcher(capacity: 1)
    let type = try actionID()
    let first = RequestID()
    let hold = HeldAction()
    let task = Task { try await dispatcher.run(first, action: type, operation: hold.perform) }
    defer { task.cancel() }
    #expect(await hold.waitForStart())
    #expect(await dispatcher.pendingCount == 1)
    await #expect(throws: LocalActionFailure.duplicate) {
        try await dispatcher.run(first, action: type) { Issue.record("Duplicate ran") }
    }
    await #expect(throws: LocalActionFailure.queueFull) {
        try await dispatcher.run(RequestID(), action: type) { Issue.record("Overflow ran") }
    }
    hold.release.continuation.finish()
    try await task.value
    #expect(await dispatcher.history.map(\.status) == [.succeeded])
    await #expect(throws: LocalActionFailure.duplicate) {
        try await dispatcher.run(first, action: type) { Issue.record("Completed request ran again") }
    }
}

@Test func emergencyStopCancelsAndBlocksUntilExplicitResume() async throws {
    let dispatcher = LocalActionDispatcher()
    let type = try actionID()
    let hold = HeldAction()
    let task = Task { try await dispatcher.run(RequestID(), action: type, operation: hold.perform) }
    defer { task.cancel() }
    #expect(await hold.waitForStart())
    await dispatcher.stop()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(await dispatcher.history.first?.status == .cancelled)
    await #expect(throws: LocalActionFailure.stopped) {
        try await dispatcher.run(RequestID(), action: type) { Issue.record("Stopped action ran") }
    }
    await dispatcher.resume()
    try await dispatcher.run(RequestID(), action: type) {}
    #expect(await dispatcher.history.first?.status == .succeeded)
}

@Test func localActionDeadlineCancelsCooperativeWork() async throws {
    let dispatcher = LocalActionDispatcher(timeout: .zero)
    let type = try actionID()
    let hold = HeldAction()
    await #expect(throws: LocalActionFailure.timedOut) {
        try await dispatcher.run(RequestID(), action: type, operation: hold.perform)
    }
    #expect(await dispatcher.pendingCount == 0)
    #expect(await dispatcher.history.first?.failure == .timedOut)
}

@Test func localActionHistoryDoesNotRetainPlatformErrors() async throws {
    struct PrivatePlatformError: Error {}
    let dispatcher = LocalActionDispatcher()
    let type = try actionID()
    await #expect(throws: LocalActionFailure.rejected) {
        try await dispatcher.run(RequestID(), action: type) { throw PrivatePlatformError() }
    }
    #expect(await dispatcher.history.first?.failure == .rejected)
}
