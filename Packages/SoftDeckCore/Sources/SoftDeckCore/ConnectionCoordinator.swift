import SoftDeckModels

public struct ConnectionTiming: Sendable {
    public let sleep: @Sendable (Duration) async throws -> Void

    public init(sleep: @escaping @Sendable (Duration) async throws -> Void) {
        self.sleep = sleep
    }

    public static var continuous: Self {
        Self(sleep: { try await ContinuousClock().sleep(for: $0) })
    }
}

public actor ConnectionCoordinator {
    private var machine = ConnectionStateMachine()
    private var operating = false
    private let connector: any SessionConnecting
    private let events: any EventPublishing
    private let timeout: TimeoutConfiguration
    private let retries: RetryPolicy
    private let timing: ConnectionTiming

    public var state: SessionState {
        machine.state
    }

    public init(
        connector: any SessionConnecting, events: any EventPublishing, timeout: TimeoutConfiguration = .connection,
        retries: RetryPolicy = .disabled, timing: ConnectionTiming = .continuous
    ) {
        self.connector = connector
        self.events = events
        self.timeout = timeout
        self.retries = retries
        self.timing = timing
    }

    public func beginDiscovery() async throws {
        try beginOperation()
        defer { operating = false }
        try await transition(.discover)
        if Task.isCancelled {
            try await close()
            throw CancellationError()
        }
    }

    /// Cancel the owning task to cancel a discovery follow-up, connection attempt or backoff.
    public func connect() async throws -> AuthenticatedSession {
        try beginOperation()
        defer { operating = false }
        try await transition(.connect)
        return try await establish()
    }

    /// Called when an authenticated session's underlying transport is lost.
    public func reconnect() async throws -> AuthenticatedSession {
        try beginOperation()
        defer { operating = false }
        guard case .connected = state else { throw ConnectionFailure.invalidTransition }
        do {
            guard let delay = retries.delay(forRetry: 1) else {
                try await transition(.retry)
                await connector.closeTransport()
                try await transition(.fail(.unavailable))
                throw ConnectionFailure.unavailable
            }
            try await transition(.retry)
            await connector.closeTransport()
            try await timing.sleep(delay)
            try Task.checkCancellation()
        } catch is CancellationError {
            try await close()
            throw CancellationError()
        } catch {
            if state == .reconnecting {
                try await transition(.fail(.unavailable))
            }
            throw ConnectionFailure.unavailable
        }
        try await transition(.connect)
        return try await establish(retriesUsed: 1)
    }

    public func disconnect() async throws {
        try beginOperation(allowCancellation: true)
        defer { operating = false }
        guard state != .disconnected else { return }
        try await close()
    }

    private func beginOperation(allowCancellation: Bool = false) throws {
        if !allowCancellation {
            try Task.checkCancellation()
        }
        guard !operating else { throw ConnectionFailure.invalidTransition }
        operating = true
    }

    private func establish(retriesUsed: Int = 0) async throws -> AuthenticatedSession {
        var retriesUsed = retriesUsed
        do {
            while true {
                try Task.checkCancellation()
                let failure: ConnectionFailure
                do {
                    try await withTimeout { [connector] in try await connector.openTransport() }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    failure = (error as? ConnectionFailure) == .timeout ? .timeout : .unavailable
                    try await retry(after: failure, attempt: &retriesUsed)
                    continue
                }
                try await transition(.transportOpened)
                let session: AuthenticatedSession
                do {
                    session = try await withTimeout { [connector] in try await connector.authenticateSession() }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    failure = (error as? ConnectionFailure) == .timeout ? .timeout : .authenticationFailed
                    try await retry(after: failure, attempt: &retriesUsed)
                    continue
                }
                try Task.checkCancellation()
                try await transition(.authenticated(session))
                try Task.checkCancellation()
                return session
            }
        } catch is CancellationError {
            try await close()
            throw CancellationError()
        }
    }

    private func retry(after failure: ConnectionFailure, attempt: inout Int) async throws {
        await connector.closeTransport()
        try Task.checkCancellation()
        guard failure.isRetryable, let delay = retries.delay(forRetry: attempt + 1) else {
            try await transition(.fail(failure))
            throw failure
        }
        attempt += 1
        try await transition(.retry)
        do {
            try await timing.sleep(delay)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try await transition(.fail(.unavailable))
            throw ConnectionFailure.unavailable
        }
        try Task.checkCancellation()
        try await transition(.connect)
    }

    private func close() async throws {
        try await transition(.disconnect)
        await connector.closeTransport()
        try await transition(.closed)
    }

    private func transition(_ event: ConnectionTransition) async throws {
        let previous = state
        try machine.apply(event)
        let next = state
        await events.publish(.connectionStateChanged(next))
        if case let .connected(session) = previous {
            await events.publish(.deviceDisconnected(session.deviceID))
        }
        if case let .connected(session) = next {
            await events.publish(.deviceConnected(session.deviceID))
        }
    }

    private func withTimeout<Value: Sendable>(
        _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let timing = timing
        let limit = timeout.limit
        return try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask(operation: operation)
            group.addTask {
                try await timing.sleep(limit)
                throw ConnectionFailure.timeout
            }
            defer { group.cancelAll() }
            guard let value = try await group.next() else { throw ConnectionFailure.unavailable }
            try Task.checkCancellation()
            return value
        }
    }
}
