public enum MessagePayload: Equatable, Sendable {
    case handshake(HandshakeMessage)
    case heartbeat(HeartbeatMessage)
    case authentication(AuthenticationMessage)
    case device(DeviceMessage)
    case action(ActionMessage)
    case synchronization(SynchronizationMessage)
    case failure(FailureMessage)

    public var type: MessageType {
        switch self {
        case let .handshake(message): message.type
        case let .heartbeat(message): message.type
        case let .authentication(message): message.type
        case let .device(message): message.type
        case let .action(message): message.type
        case let .synchronization(message): message.type
        case let .failure(message): message.type
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type.family {
        case .handshake: try .handshake(HandshakeMessage(type: type, from: decoder))
        case .heartbeat: try .heartbeat(HeartbeatMessage(type: type, from: decoder))
        case .authentication: try .authentication(AuthenticationMessage(type: type, from: decoder))
        case .device: try .device(DeviceMessage(type: type, from: decoder))
        case .action: try .action(ActionMessage(type: type, from: decoder))
        case .synchronization: try .synchronization(SynchronizationMessage(type: type, from: decoder))
        case .failure: try .failure(FailureMessage(type: type, from: decoder))
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .handshake(message): try message.encode(to: encoder)
        case let .heartbeat(message): try message.encode(to: encoder)
        case let .authentication(message): try message.encode(to: encoder)
        case let .device(message): try message.encode(to: encoder)
        case let .action(message): try message.encode(to: encoder)
        case let .synchronization(message): try message.encode(to: encoder)
        case let .failure(message): try message.encode(to: encoder)
        }
    }
}

public enum HandshakeMessage: Equatable, Sendable {
    case hello(Hello)
    case welcome(Welcome)
    case disconnect(Disconnect)

    var type: MessageType {
        switch self {
        case .hello: .hello
        case .welcome: .welcome
        case .disconnect: .disconnect
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type {
        case .hello: try .hello(Hello(from: decoder))
        case .welcome: try .welcome(Welcome(from: decoder))
        case .disconnect: try .disconnect(Disconnect(from: decoder))
        default: throw ProtocolFailure.invalidPayload
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .hello(body): try body.encode(to: encoder)
        case let .welcome(body): try body.encode(to: encoder)
        case let .disconnect(body): try body.encode(to: encoder)
        }
    }
}

public enum HeartbeatMessage: Equatable, Sendable {
    case ping(Heartbeat)
    case pong(Heartbeat)

    var type: MessageType {
        switch self {
        case .ping: .ping
        case .pong: .pong
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type {
        case .ping: try .ping(Heartbeat(from: decoder))
        case .pong: try .pong(Heartbeat(from: decoder))
        default: throw ProtocolFailure.invalidPayload
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .ping(body): try body.encode(to: encoder)
        case let .pong(body): try body.encode(to: encoder)
        }
    }
}

public enum AuthenticationMessage: Equatable, Sendable {
    case challenge(AuthenticationChallenge)
    case response(AuthenticationResponse)
    case result(AuthenticationResult)

    var type: MessageType {
        switch self {
        case .challenge: .authenticationChallenge
        case .response: .authenticationResponse
        case .result: .authenticationResult
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type {
        case .authenticationChallenge: try .challenge(AuthenticationChallenge(from: decoder))
        case .authenticationResponse: try .response(AuthenticationResponse(from: decoder))
        case .authenticationResult: try .result(AuthenticationResult(from: decoder))
        default: throw ProtocolFailure.invalidPayload
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .challenge(body): try body.encode(to: encoder)
        case let .response(body): try body.encode(to: encoder)
        case let .result(body): try body.encode(to: encoder)
        }
    }
}

public enum DeviceMessage: Equatable, Sendable {
    case information(DeviceInformation)
    case capabilities(DeviceCapabilitiesPayload)
    case status(DeviceStatus)

    var type: MessageType {
        switch self {
        case .information: .deviceInformation
        case .capabilities: .deviceCapabilities
        case .status: .deviceStatus
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type {
        case .deviceInformation: try .information(DeviceInformation(from: decoder))
        case .deviceCapabilities: try .capabilities(DeviceCapabilitiesPayload(from: decoder))
        case .deviceStatus: try .status(DeviceStatus(from: decoder))
        default: throw ProtocolFailure.invalidPayload
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .information(body): try body.encode(to: encoder)
        case let .capabilities(body): try body.encode(to: encoder)
        case let .status(body): try body.encode(to: encoder)
        }
    }
}

public enum ActionMessage: Equatable, Sendable {
    case executionRequest(ActionRequestPayload)
    case executionResult(ActionResultPayload)
    case cancellationRequest(ActionCancellationRequest)

    var type: MessageType {
        switch self {
        case .executionRequest: .actionExecutionRequest
        case .executionResult: .actionExecutionResult
        case .cancellationRequest: .actionCancellationRequest
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type {
        case .actionExecutionRequest: try .executionRequest(ActionRequestPayload(from: decoder))
        case .actionExecutionResult: try .executionResult(ActionResultPayload(from: decoder))
        case .actionCancellationRequest: try .cancellationRequest(ActionCancellationRequest(from: decoder))
        default: throw ProtocolFailure.invalidPayload
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .executionRequest(body): try body.encode(to: encoder)
        case let .executionResult(body): try body.encode(to: encoder)
        case let .cancellationRequest(body): try body.encode(to: encoder)
        }
    }
}

public enum SynchronizationMessage: Equatable, Sendable {
    case snapshotRequest(SnapshotRequest)
    case snapshotResponse(SnapshotResponse)
    case configurationUpdate(ConfigurationUpdate)
    case acknowledgement(Acknowledgement)

    var type: MessageType {
        switch self {
        case .snapshotRequest: .snapshotRequest
        case .snapshotResponse: .snapshotResponse
        case .configurationUpdate: .configurationUpdate
        case .acknowledgement: .acknowledgement
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type {
        case .snapshotRequest: try .snapshotRequest(SnapshotRequest(from: decoder))
        case .snapshotResponse: try .snapshotResponse(SnapshotResponse(from: decoder))
        case .configurationUpdate: try .configurationUpdate(ConfigurationUpdate(from: decoder))
        case .acknowledgement: try .acknowledgement(Acknowledgement(from: decoder))
        default: throw ProtocolFailure.invalidPayload
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .snapshotRequest(body): try body.encode(to: encoder)
        case let .snapshotResponse(body): try body.encode(to: encoder)
        case let .configurationUpdate(body): try body.encode(to: encoder)
        case let .acknowledgement(body): try body.encode(to: encoder)
        }
    }
}

public enum FailureMessage: Equatable, Sendable {
    case protocolError(ProtocolErrorPayload)
    case validationError(ValidationErrorPayload)
    case unsupportedMessage(UnsupportedMessageError)

    var type: MessageType {
        switch self {
        case .protocolError: .protocolError
        case .validationError: .validationError
        case .unsupportedMessage: .unsupportedMessageError
        }
    }

    init(type: MessageType, from decoder: any Decoder) throws {
        self = switch type {
        case .protocolError: try .protocolError(ProtocolErrorPayload(from: decoder))
        case .validationError: try .validationError(ValidationErrorPayload(from: decoder))
        case .unsupportedMessageError: try .unsupportedMessage(UnsupportedMessageError(from: decoder))
        default: throw ProtocolFailure.invalidPayload
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case let .protocolError(body): try body.encode(to: encoder)
        case let .validationError(body): try body.encode(to: encoder)
        case let .unsupportedMessage(body): try body.encode(to: encoder)
        }
    }
}
