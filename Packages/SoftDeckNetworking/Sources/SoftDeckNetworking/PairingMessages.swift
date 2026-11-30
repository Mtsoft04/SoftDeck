import CryptoKit
import Foundation
import Network
import SoftDeckSecurity

public enum PairingLimits {
    public static let version = 1
    public static let messageBytes = 4096
    public static let invitationBytes = 2048
    public static let connections = 3
    public static let requestBudget = 12
    public static let perHostBudget = 4
    public static let lifetime: Duration = .seconds(90)
    public static let alpn = "softdeck-pairing/1"
}

public struct PairingInvitation: Codable, Sendable {
    public let version: Int
    public let id: UUID
    public let pin: Data
    public let service: String
    public let expires: Date
    private let secret: Data
    public let host: String?

    public init(pin: Data, service: String, expires: Date) throws {
        version = PairingLimits.version
        id = UUID()
        self.pin = pin
        self.service = service
        self.expires = expires
        host = nil
        secret = try PairingRandom.nonce()
        try validate()
    }

    public init(text: String) throws {
        guard text.utf8.count <= PairingLimits.invitationBytes, text.hasPrefix("softdeck-pair:"),
              let data = Data(base64Encoded: String(text.dropFirst("softdeck-pair:".count)))
        else { throw PairingError.invalidInvitation }
        do {
            self = try JSONDecoder().decode(Self.self, from: data)
        } catch { throw PairingError.invalidInvitation }
        try validate()
    }

    public func text() throws -> String {
        let result = try "softdeck-pair:" + (JSONEncoder().encode(self)).base64EncodedString()
        guard result.utf8.count <= PairingLimits.invitationBytes else { throw PairingError.invalidInvitation }
        return result
    }

    public func validate(now: Date = Date()) throws {
        guard version == PairingLimits.version else { throw PairingError.protocolMismatch }
        guard pin.count == 32, secret.count == 32, !service.isEmpty, service.utf8.count <= 63,
              !service.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { throw PairingError.invalidInvitation }
        if let host {
            guard let address = IPv4Address(host), address.debugDescription == host else {
                throw PairingError.invalidInvitation
            }
            _ = try PairingBonjour.manual(host: host, port: "8270")
        }
        guard expires > now, expires.timeIntervalSince(now) <= 300 else { throw PairingError.expiredInvitation }
    }

    func proof(exporter: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: invitationBinding(exporter), using: SymmetricKey(data: secret)))
    }

    func allows(_ proof: Data, exporter: Data) -> Bool {
        proof.count == 32 && HMAC<SHA256>.isValidAuthenticationCode(
            proof, authenticating: invitationBinding(exporter), using: SymmetricKey(data: secret)
        )
    }

    private func invitationBinding(_ exporter: Data) -> Data {
        Data("SoftDeck invitation v1".utf8) + Data(id.uuidString.lowercased().utf8) + exporter
    }
}

enum PairingMessage: Codable, Sendable {
    case hello(version: Int, invitation: UUID, proof: Data, peer: PairingPeer)
    case challenge(nonce: Data, peer: PairingPeer, signature: Data)
    case proof(signature: Data)
    case approval(signature: Data)
    case confirmation(signature: Data)
    case acknowledgement(signature: Data)
    case receipt(signature: Data)
    case rejected

    func encoded() throws -> Data {
        let data = try JSONEncoder().encode(self)
        guard data.count <= PairingLimits.messageBytes else { throw PairingError.invalidMessage }
        return data
    }

    static func decode(_ bytes: Data) throws -> Self {
        guard (1 ... PairingLimits.messageBytes).contains(bytes.count) else { throw PairingError.invalidMessage }
        do {
            return try JSONDecoder().decode(Self.self, from: bytes)
        } catch { throw PairingError.invalidMessage }
    }
}

struct PairingTranscript {
    enum Purpose: String {
        case macChallenge, mobileProof, macApproval, mobileConfirmation, macAcknowledgement, mobileReceipt
    }

    private let bytes: Data

    init(invitation: UUID, exporter: Data, nonce: Data, mobile: PairingPeer, mac: PairingPeer) throws {
        guard exporter.count == 32, nonce.count == 32 else { throw PairingError.invalidMessage }
        try mobile.validateMobileController()
        try mac.validateDesktopAgent()
        let fields = [Data([1]), Self.uuid(invitation), exporter, nonce] + Self.fields(mobile) + Self.fields(mac)
        bytes = fields.reduce(into: Data("SoftDeck TLS pairing transcript v1".utf8)) { result, field in
            var size = UInt32(field.count).bigEndian
            withUnsafeBytes(of: &size) { result.append(contentsOf: $0) }
            result.append(field)
        }
    }

    func message(_ purpose: Purpose) -> Data {
        Data((purpose.rawValue + "\u{0}").utf8) + bytes
    }

    var comparisonCode: String {
        let prefix = SHA256.hash(data: Data("SoftDeck comparison v1".utf8) + bytes).prefix(4)
        let number = prefix.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return String(format: "%06u", number % 1_000_000)
    }

    private static func uuid(_ value: UUID) -> Data {
        Data(value.uuidString.lowercased().utf8)
    }

    private static func fields(_ peer: PairingPeer) -> [Data] {
        [
            uuid(peer.id.rawValue), Data(peer.name.utf8), Data(peer.platform.rawValue.utf8),
            Data(peer.applicationVersion.utf8), Data([1]), peer.publicKey,
        ]
    }
}
