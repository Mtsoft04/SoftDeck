import Foundation
import SoftDeckModels

public enum MessageType: String, Codable, CaseIterable, Sendable {
    case hello
    case welcome
    case disconnect
    case ping
    case pong
    case authenticationChallenge
    case authenticationResponse
    case authenticationResult
    case deviceInformation
    case deviceCapabilities
    case deviceStatus
    case actionExecutionRequest
    case actionExecutionResult
    case actionCancellationRequest
    case snapshotRequest
    case snapshotResponse
    case configurationUpdate
    case acknowledgement
    case protocolError
    case validationError
    case unsupportedMessageError

    var requiresCorrelation: Bool {
        switch self {
        case .welcome, .pong, .authenticationResponse, .authenticationResult, .actionExecutionResult,
             .snapshotResponse, .acknowledgement, .protocolError, .validationError, .unsupportedMessageError:
            true
        default:
            false
        }
    }

    var family: MessageFamily {
        switch self {
        case .hello, .welcome, .disconnect: .handshake
        case .ping, .pong: .heartbeat
        case .authenticationChallenge, .authenticationResponse, .authenticationResult: .authentication
        case .deviceInformation, .deviceCapabilities, .deviceStatus: .device
        case .actionExecutionRequest, .actionExecutionResult, .actionCancellationRequest: .action
        case .snapshotRequest, .snapshotResponse, .configurationUpdate, .acknowledgement: .synchronization
        case .protocolError, .validationError, .unsupportedMessageError: .failure
        }
    }
}

enum MessageFamily {
    case handshake
    case heartbeat
    case authentication
    case device
    case action
    case synchronization
    case failure
}

public struct MessageEnvelope: Equatable, Sendable {
    public let version: ProtocolVersion
    public let id: MessageID
    public let correlationID: MessageID?
    public let timestamp: Date
    /// Untrusted metadata. An authenticated session determines peer identity.
    public let senderID: DeviceID
    public let payload: MessagePayload

    public init(
        version: ProtocolVersion, id: MessageID, correlationID: MessageID? = nil, timestamp: Date,
        senderID: DeviceID, payload: MessagePayload
    ) {
        self.version = version
        self.id = id
        self.correlationID = correlationID
        self.timestamp = timestamp
        self.senderID = senderID
        self.payload = payload
    }
}

extension MessageEnvelope: Codable {
    private enum CodingKeys: String, CodingKey {
        case version, id, correlationID, type, timestamp, senderID, payload
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(ProtocolVersion.self, forKey: .version)
        id = try container.decode(MessageID.self, forKey: .id)
        correlationID = try container.decodeIfPresent(MessageID.self, forKey: .correlationID)
        timestamp = try container.decode(Date.self, forKey: .timestamp)
        senderID = try container.decode(DeviceID.self, forKey: .senderID)
        let type = try container.decode(MessageType.self, forKey: .type)
        let body = try container.superDecoder(forKey: .payload)
        payload = try MessagePayload(type: type, from: body)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(correlationID, forKey: .correlationID)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encode(senderID, forKey: .senderID)
        try container.encode(payload.type, forKey: .type)
        try payload.encode(to: container.superEncoder(forKey: .payload))
    }
}
