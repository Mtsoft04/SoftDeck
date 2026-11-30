import Foundation
import SoftDeckModels

public struct DeviceIdentity: Equatable, Sendable {
    public let deviceID: DeviceID
    public let credentialReference: SecureStorageKey

    public init(deviceID: DeviceID, credentialReference: SecureStorageKey) {
        self.deviceID = deviceID
        self.credentialReference = credentialReference
    }
}

public enum DeviceTrust: Equatable, Sendable {
    case unknown, trusted(DeviceIdentity), revoked
}

public protocol DeviceTrustStore: Sendable {
    func trust(for id: DeviceID) async throws -> DeviceTrust
}

public struct PairingSession: Equatable, Sendable {
    public let id: SessionID
    public let candidateDeviceID: DeviceID
    public let expiresAt: Date

    public init(id: SessionID, candidateDeviceID: DeviceID, expiresAt: Date) {
        self.id = id
        self.candidateDeviceID = candidateDeviceID
        self.expiresAt = expiresAt
    }
}

public protocol DevicePairing: Sendable {
    func confirm(_ session: PairingSession) async throws -> DeviceIdentity
    func cancel(_ sessionID: SessionID) async
}

public protocol SessionAuthenticating: Sendable {
    /// Verify a proof against locally trusted credentials. A claim alone grants no identity.
    func authenticate(claimedDeviceID: DeviceID, proof: Data) async throws -> AuthenticatedSession
}

public enum AuthenticationFailure: String, Error, Sendable {
    case rejected = "authentication.rejected"
}

public enum AuthorizationFailure: String, Error, Sendable {
    case unauthenticated = "authorization.unauthenticated"
    case denied = "authorization.denied"
}

public enum SecureStorageFailure: String, Error, Sendable {
    case unavailable = "secure_storage.unavailable"
}

public protocol ActionAuthorizing: Sendable {
    func authorize(session: AuthenticatedSession, action: ActionTypeID) async throws
}

public protocol PermissionChecking: Sendable {
    func allows(_ permissions: Set<ActionPermission>, for session: AuthenticatedSession) async -> Bool
}

public protocol CapabilityChecking: Sendable {
    func supports(_ capabilities: DeviceCapabilities, for session: AuthenticatedSession) async -> Bool
}

public struct DenyActionAuthorization: ActionAuthorizing {
    public init() {}

    public func authorize(session _: AuthenticatedSession, action _: ActionTypeID) async throws {
        try Task.checkCancellation()
        throw AuthorizationFailure.denied
    }
}

public struct DenySessionAuthentication: SessionAuthenticating {
    public init() {}

    public func authenticate(claimedDeviceID _: DeviceID, proof _: Data) async throws -> AuthenticatedSession {
        try Task.checkCancellation()
        throw AuthenticationFailure.rejected
    }
}

public struct UnavailableSecureStorage: SecureStorage {
    public init() {}

    public func read(_: SecureStorageKey) async throws -> Data? {
        try Task.checkCancellation()
        throw SecureStorageFailure.unavailable
    }

    public func write(_: Data, for _: SecureStorageKey) async throws {
        try Task.checkCancellation()
        throw SecureStorageFailure.unavailable
    }

    public func remove(_: SecureStorageKey) async throws {
        try Task.checkCancellation()
        throw SecureStorageFailure.unavailable
    }
}

public struct DenyActionRequirements: PermissionChecking, CapabilityChecking {
    public init() {}

    public func allows(_: Set<ActionPermission>, for _: AuthenticatedSession) async -> Bool {
        false
    }

    public func supports(_: DeviceCapabilities, for _: AuthenticatedSession) async -> Bool {
        false
    }
}
