import Foundation
import SoftDeckModels

public enum ProtocolFailure: String, Error, Sendable {
    case invalidEnvelope = "protocol.invalid_envelope"
    case invalidPayload = "protocol.invalid_payload"
    case unsupportedVersion = "protocol.unsupported_version"
    case unsupportedMessage = "protocol.unsupported_message"
    case messageTooLarge = "protocol.message_too_large"
}

public struct ProtocolCodec: Sendable {
    public static let maximumMessageBytes = 65536
    public static let currentVersion = ProtocolVersion(major: 1, minor: 0)

    private struct Header: Decodable {
        let version: ProtocolVersion
        let type: String
    }

    public init() {}

    public func supports(_ version: ProtocolVersion) -> Bool {
        version.major == Self.currentVersion.major && version.minor <= Self.currentVersion.minor
    }

    public func negotiate(_ peerVersions: [ProtocolVersion]) throws -> ProtocolVersion {
        guard let agreed = peerVersions.filter({ supports($0) }).max() else {
            throw ProtocolFailure.unsupportedVersion
        }
        return agreed
    }

    public func encode(_ message: MessageEnvelope) throws -> Data {
        try validate(message)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(message)
        guard data.count <= Self.maximumMessageBytes else { throw ProtocolFailure.messageTooLarge }
        return data
    }

    public func decode(_ data: Data) throws -> MessageEnvelope {
        guard data.count <= Self.maximumMessageBytes else { throw ProtocolFailure.messageTooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        guard let header = try? decoder.decode(Header.self, from: data) else {
            throw ProtocolFailure.invalidEnvelope
        }
        guard supports(header.version) else { throw ProtocolFailure.unsupportedVersion }
        guard MessageType(rawValue: header.type) != nil else { throw ProtocolFailure.unsupportedMessage }
        guard let envelope = try? decoder.decode(MessageEnvelope.self, from: data) else {
            throw ProtocolFailure.invalidPayload
        }
        try validate(envelope)
        return envelope
    }

    public func validate(_ message: MessageEnvelope) throws {
        guard supports(message.version) else { throw ProtocolFailure.unsupportedVersion }
        guard Self.validTimestamp(message.timestamp), message.correlationID != message.id,
              !message.payload.type.requiresCorrelation || message.correlationID != nil
        else { throw ProtocolFailure.invalidEnvelope }
        try validatePayload(message.payload, version: message.version)
    }

    static func validTimestamp(_ date: Date) -> Bool {
        (0 ... 253_402_300_799).contains(date.timeIntervalSince1970)
    }
}
