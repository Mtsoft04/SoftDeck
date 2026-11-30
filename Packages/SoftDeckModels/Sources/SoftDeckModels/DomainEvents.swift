import Foundation

public struct ActionExecutionRequest: Equatable, Sendable {
    public let id: RequestID
    public let typeID: ActionTypeID
    public let schemaVersion: UInt16
    public let configuration: ActionConfiguration

    public init(id: RequestID, typeID: ActionTypeID, schemaVersion: UInt16, configuration: ActionConfiguration) throws {
        guard schemaVersion > 0 else { throw DomainError.invalidConfiguration }
        self.id = id
        self.typeID = typeID
        self.schemaVersion = schemaVersion
        self.configuration = configuration
    }
}

public struct AuthenticatedSession: Equatable, Sendable {
    public let id: SessionID
    public let deviceID: DeviceID

    /// Created at the authentication boundary from verified peer identity.
    public init(id: SessionID, deviceID: DeviceID) {
        self.id = id
        self.deviceID = deviceID
    }
}

public enum ConnectionFailure: String, Error, Sendable {
    case invalidTransition = "connection.invalid_transition"
    case unavailable = "connection.unavailable"
    case timeout = "connection.timeout"
    case authenticationFailed = "connection.authentication_failed"

    public var isRetryable: Bool {
        self == .unavailable || self == .timeout
    }
}

public enum SessionState: Equatable, Sendable {
    case disconnected
    case discovering
    case connecting
    case authenticating
    case connected(AuthenticatedSession)
    case reconnecting
    case disconnecting
    case failed(ConnectionFailure)
}

public enum DomainEvent: Equatable, Sendable {
    case profileCreated(ProfileID)
    case profileUpdated(ProfileID)
    case profileDeleted(ProfileID)
    case deckCreated(DeckID)
    case deckUpdated(DeckID)
    case deckDeleted(DeckID)
    case buttonUpdated(ButtonID)
    case buttonRemoved(ButtonID)
    case activeProfileChanged(ProfileID?)
    case activeDeckChanged(DeckID?)
    case deviceDiscovered(DeviceID)
    case deviceConnected(DeviceID)
    case deviceDisconnected(DeviceID)
    case connectionStateChanged(SessionState)
    case actionExecutionRequested(RequestID)
    case actionExecutionCompleted(ExecutionID)
    case settingsChanged(ApplicationSettings)
}

public struct EventRecord: Identifiable, Equatable, Sendable {
    public let id: EventID
    public let timestamp: Date
    public let event: DomainEvent

    public init(id: EventID, timestamp: Date, event: DomainEvent) {
        self.id = id
        self.timestamp = timestamp
        self.event = event
    }
}

public protocol EventPublishing: Sendable {
    func publish(_ event: DomainEvent) async
}

public protocol SessionConnecting: Sendable {
    func openTransport() async throws
    func authenticateSession() async throws -> AuthenticatedSession
    /// Releases any partially opened transport. Safe after failed attempts.
    func closeTransport() async
}
