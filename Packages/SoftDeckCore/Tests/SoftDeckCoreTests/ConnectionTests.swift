@testable import SoftDeckCore
import SoftDeckModels
import Testing

private actor EventRecorder: EventPublishing {
    private(set) var events: [DomainEvent] = []
    func publish(_ event: DomainEvent) {
        events.append(event)
    }
}

private actor SessionConnector: SessionConnecting {
    let session = AuthenticatedSession(id: SessionID(), deviceID: DeviceID())
    var remainingFailures: Int
    let shouldReject: Bool
    private(set) var opens = 0

    init(remainingFailures: Int = 0, shouldReject: Bool = false) {
        self.remainingFailures = remainingFailures
        self.shouldReject = shouldReject
    }

    func openTransport() throws {
        opens += 1
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw ConnectionFailure.unavailable
        }
    }

    func authenticateSession() throws -> AuthenticatedSession {
        if shouldReject {
            throw ConnectionFailure.authenticationFailed
        }
        return session
    }

    func closeTransport() {}
}

private actor TestTiming {
    private(set) var backoffs: [Duration] = []

    func sleep(_ duration: Duration) async throws {
        if duration == .seconds(5) {
            await suspendUntilCancelled()
        } else {
            backoffs.append(duration)
        }
        try Task.checkCancellation()
    }
}

private func suspendUntilCancelled() async {
    let channel = AsyncStream.makeStream(of: Void.self)
    var iterator = channel.stream.makeAsyncIterator()
    _ = await iterator.next()
    channel.continuation.finish()
}

@Test func stateMachineRejectsAuthenticationBeforeTransport() throws {
    var machine = ConnectionStateMachine()
    let session = AuthenticatedSession(id: SessionID(), deviceID: DeviceID())
    #expect(throws: ConnectionFailure.invalidTransition) { try machine.apply(.authenticated(session)) }
    #expect(machine.state == .disconnected)
    try machine.apply(.connect)
    #expect(throws: ConnectionFailure.invalidTransition) { try machine.apply(.authenticated(session)) }
    try machine.apply(.transportOpened)
    try machine.apply(.authenticated(session))
    #expect(machine.state == .connected(session))
}

@Test func coordinatorPublishesAuthenticatedConnectionAndReconnectsWithBoundedBackoff() async throws {
    let connector = SessionConnector(remainingFailures: 1)
    let events = EventRecorder()
    let timer = TestTiming()
    let policy = try RetryPolicy(maximumRetries: 2, initialDelayMilliseconds: 50, maximumDelayMilliseconds: 200)
    let coordinator = ConnectionCoordinator(
        connector: connector, events: events, retries: policy, timing: ConnectionTiming(sleep: timer.sleep)
    )

    try await coordinator.beginDiscovery()
    let session = try await coordinator.connect()
    #expect(await coordinator.state == .connected(session))
    #expect(try await coordinator.reconnect() == session)
    try await coordinator.disconnect()
    #expect(await coordinator.state == .disconnected)
    #expect(await connector.opens == 3)
    #expect(await timer.backoffs == [.milliseconds(50), .milliseconds(50)])
    #expect(await events.events == [
        .connectionStateChanged(.discovering), .connectionStateChanged(.connecting),
        .connectionStateChanged(.reconnecting), .connectionStateChanged(.connecting),
        .connectionStateChanged(.authenticating), .connectionStateChanged(.connected(session)),
        .deviceConnected(session.deviceID), .connectionStateChanged(.reconnecting),
        .deviceDisconnected(session.deviceID), .connectionStateChanged(.connecting),
        .connectionStateChanged(.authenticating), .connectionStateChanged(.connected(session)),
        .deviceConnected(session.deviceID), .connectionStateChanged(.disconnecting),
        .deviceDisconnected(session.deviceID), .connectionStateChanged(.disconnected),
    ])
}

@Test func coordinatorDoesNotRetryRejectedAuthentication() async throws {
    let connector = SessionConnector(shouldReject: true)
    let timer = TestTiming()
    let coordinator = try ConnectionCoordinator(
        connector: connector, events: EventRecorder(),
        retries: RetryPolicy(maximumRetries: 2, initialDelayMilliseconds: 50, maximumDelayMilliseconds: 100),
        timing: ConnectionTiming(sleep: timer.sleep)
    )
    await #expect(throws: ConnectionFailure.authenticationFailed) { try await coordinator.connect() }
    #expect(await coordinator.state == .failed(.authenticationFailed))
    #expect(await connector.opens == 1)
    #expect(await timer.backoffs.isEmpty)
}

private struct SuspendedConnector: SessionConnecting {
    let opened: AsyncStream<Void>.Continuation

    func openTransport() async throws {
        opened.yield(())
        await suspendUntilCancelled()
        try Task.checkCancellation()
    }

    func authenticateSession() throws -> AuthenticatedSession {
        throw ConnectionFailure.authenticationFailed
    }

    func closeTransport() {}
}

@Test func coordinatorTimesOutWithoutPublishingConnected() async {
    let channel = AsyncStream.makeStream(of: Void.self)
    defer { channel.continuation.finish() }
    let coordinator = ConnectionCoordinator(
        connector: SuspendedConnector(opened: channel.continuation), events: EventRecorder(),
        timing: ConnectionTiming(sleep: { _ in })
    )
    await #expect(throws: ConnectionFailure.timeout) { try await coordinator.connect() }
    #expect(await coordinator.state == .failed(.timeout))
}

@Test func cancelledConnectionClosesTransportAndReturnsToDisconnected() async {
    let channel = AsyncStream.makeStream(of: Void.self)
    defer { channel.continuation.finish() }
    let coordinator = ConnectionCoordinator(
        connector: SuspendedConnector(opened: channel.continuation), events: EventRecorder(),
        timing: ConnectionTiming(sleep: { _ in
            await suspendUntilCancelled()
            try Task.checkCancellation()
        })
    )
    let task = Task { try await coordinator.connect() }
    var iterator = channel.stream.makeAsyncIterator()
    await iterator.next()
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(await coordinator.state == .disconnected)
}
