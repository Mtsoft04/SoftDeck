import Foundation
import SoftDeckModels

public struct Hello: Codable, Equatable, Sendable {
    public let versions: [ProtocolVersion]
    public init(versions: [ProtocolVersion]) {
        self.versions = versions
    }
}

public struct Welcome: Codable, Equatable, Sendable {
    public let selectedVersion: ProtocolVersion
    public init(selectedVersion: ProtocolVersion) {
        self.selectedVersion = selectedVersion
    }
}

public struct Disconnect: Codable, Equatable, Sendable {
    public enum Reason: String, Codable, Sendable { case normal, protocolViolation, authenticationRequired }
    public let reason: Reason
    public init(reason: Reason) {
        self.reason = reason
    }
}

public struct Heartbeat: Codable, Equatable, Sendable {
    public let sequence: UInt32
    public init(sequence: UInt32) {
        self.sequence = sequence
    }
}

public struct AuthenticationChallenge: Codable, Equatable, Sendable {
    public let requestID: RequestID
    public let challenge: Data

    public init(requestID: RequestID, challenge: Data) {
        self.requestID = requestID
        self.challenge = challenge
    }
}

public struct AuthenticationResponse: Codable, Equatable, Sendable {
    public let requestID: RequestID
    public let proof: Data

    public init(requestID: RequestID, proof: Data) {
        self.requestID = requestID
        self.proof = proof
    }
}

public struct AuthenticationResult: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable { case accepted, denied }
    public let status: Status
    public let sessionID: SessionID?

    public init(status: Status, sessionID: SessionID? = nil) {
        self.status = status
        self.sessionID = sessionID
    }
}

public struct DeviceInformation: Codable, Equatable, Sendable {
    public let displayName: String
    public let platform: DevicePlatform
    public let operatingSystemVersion: String
    public let applicationVersion: String

    public init(
        displayName: String, platform: DevicePlatform, operatingSystemVersion: String, applicationVersion: String
    ) {
        self.displayName = displayName
        self.platform = platform
        self.operatingSystemVersion = operatingSystemVersion
        self.applicationVersion = applicationVersion
    }
}

public struct DeviceCapabilitiesPayload: Codable, Equatable, Sendable {
    public let values: [DeviceCapability]
    public init(values: [DeviceCapability]) {
        self.values = values
    }
}

public struct DeviceStatus: Codable, Equatable, Sendable {
    public let agentStatus: AgentStatus
    public let connectedDeviceCount: UInt16

    public init(agentStatus: AgentStatus, connectedDeviceCount: UInt16) {
        self.agentStatus = agentStatus
        self.connectedDeviceCount = connectedDeviceCount
    }
}

public struct ActionRequestPayload: Codable, Equatable, Sendable {
    public let requestID: RequestID
    public let typeID: ActionTypeID
    public let schemaVersion: UInt16
    public let configuration: ActionConfiguration

    public init(requestID: RequestID, typeID: ActionTypeID, schemaVersion: UInt16, configuration: ActionConfiguration) {
        self.requestID = requestID
        self.typeID = typeID
        self.schemaVersion = schemaVersion
        self.configuration = configuration
    }

    public func domainRequest() throws -> ActionExecutionRequest {
        try ActionExecutionRequest(
            id: requestID, typeID: typeID, schemaVersion: schemaVersion, configuration: configuration
        )
    }
}

public struct ActionResultPayload: Codable, Equatable, Sendable {
    public let executionID: ExecutionID
    public let status: ActionExecutionStatus
    public let startedAt: Date
    public let finishedAt: Date?
    public let failure: ExecutionFailure?
    public let output: ActionConfiguration?

    public init(_ result: ExecutionResult) {
        executionID = result.id
        status = result.status
        startedAt = result.startedAt
        finishedAt = result.finishedAt
        failure = result.failure
        output = result.output
    }

    public func domainResult() throws -> ExecutionResult {
        try ExecutionResult(
            id: executionID, status: status, startedAt: startedAt,
            finishedAt: finishedAt, failure: failure, output: output
        )
    }
}

public struct ActionCancellationRequest: Codable, Equatable, Sendable {
    public let executionID: ExecutionID
    public init(executionID: ExecutionID) {
        self.executionID = executionID
    }
}

public struct SnapshotRequest: Codable, Equatable, Sendable {
    public let knownRevision: UInt64?
    public init(knownRevision: UInt64? = nil) {
        self.knownRevision = knownRevision
    }
}

public struct SnapshotResponse: Codable, Equatable, Sendable {
    public let revision: UInt64
    public let configuration: ActionConfiguration

    public init(revision: UInt64, configuration: ActionConfiguration) {
        self.revision = revision
        self.configuration = configuration
    }
}

public struct ConfigurationUpdate: Codable, Equatable, Sendable {
    public let baseRevision: UInt64
    public let configuration: ActionConfiguration

    public init(baseRevision: UInt64, configuration: ActionConfiguration) {
        self.baseRevision = baseRevision
        self.configuration = configuration
    }
}

public struct Acknowledgement: Codable, Equatable, Sendable {
    public let revision: UInt64?
    public init(revision: UInt64? = nil) {
        self.revision = revision
    }
}

public struct ProtocolErrorPayload: Codable, Equatable, Sendable {
    public enum Code: String, Codable, Sendable { case unsupportedVersion, invalidState, authenticationRequired }
    public let code: Code
    public init(code: Code) {
        self.code = code
    }
}

public struct ValidationErrorPayload: Codable, Equatable, Sendable {
    public enum Field: String, Codable, Sendable { case envelope, payload, configuration }
    public let field: Field
    public init(field: Field) {
        self.field = field
    }
}

public struct UnsupportedMessageError: Codable, Equatable, Sendable {
    public let rejectedType: String
    public init(rejectedType: String) {
        self.rejectedType = rejectedType
    }
}
