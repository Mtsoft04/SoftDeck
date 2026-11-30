import CryptoKit
import Foundation
import Network
import Security
import SoftDeckSecurity

protocol PairingLink: Sendable {
    func send(_ message: PairingMessage) async throws
    func receive() async throws -> PairingMessage
}

struct PairingTLSChannel: PairingLink {
    private enum OpenEvent: Sendable {
        case connection(NWConnection.State)
        case rejectedPin
    }

    private let connection: NWConnection
    private let events: AsyncStream<OpenEvent>
    private let updates: AsyncStream<OpenEvent>.Continuation

    init(connection: NWConnection) {
        let stream = AsyncStream<OpenEvent>.makeStream(bufferingPolicy: .bufferingNewest(8))
        self.init(connection: connection, events: stream.stream, updates: stream.continuation)
    }

    private init(
        connection: NWConnection, events: AsyncStream<OpenEvent>, updates: AsyncStream<OpenEvent>.Continuation
    ) {
        self.connection = connection
        self.events = events
        self.updates = updates
    }

    static func client(endpoint: NWEndpoint, pin: Data) throws -> Self {
        guard pin.count == 32 else { throw PairingError.invalidInvitation }
        let stream = AsyncStream<OpenEvent>.makeStream(bufferingPolicy: .bufferingNewest(8))
        let tls = pinnedOptions(pin: pin, alpn: PairingLimits.alpn) {
            stream.continuation.yield(.rejectedPin)
        }
        let connection = NWConnection(to: endpoint, using: NWParameters(tls: tls))
        return Self(connection: connection, events: stream.stream, updates: stream.continuation)
    }

    static func pinnedOptions(
        pin: Data, alpn: String, rejected: @escaping @Sendable () -> Void
    ) -> NWProtocolTLS.Options {
        let tls = options(alpn: alpn)
        sec_protocol_options_set_peer_authentication_required(tls.securityProtocolOptions, true)
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, trust, completion in
            let peer = sec_trust_copy_ref(trust).takeRetainedValue()
            guard let leaf = (SecTrustCopyCertificateChain(peer) as? [SecCertificate])?.first else {
                rejected()
                completion(false)
                return
            }
            let digest = Data(SHA256.hash(data: SecCertificateCopyData(leaf) as Data))
            let matches = digest == pin
            if !matches {
                rejected()
            }
            completion(matches)
        }, DispatchQueue(label: "softdeck.tls.verify"))
        return tls
    }

    static func options(alpn: String = PairingLimits.alpn) -> NWProtocolTLS.Options {
        let tls = NWProtocolTLS.Options()
        let protocolOptions = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(protocolOptions, .TLSv13)
        sec_protocol_options_add_tls_application_protocol(protocolOptions, alpn)
        sec_protocol_options_set_tls_resumption_enabled(protocolOptions, false)
        return tls
    }

    func open() async throws -> Data {
        connection.stateUpdateHandler = { updates.yield(.connection($0)) }
        defer {
            updates.finish()
            connection.stateUpdateHandler = nil
        }
        connection.start(queue: DispatchQueue(label: "softdeck.pairing.connection"))
        for await event in events {
            guard case let .connection(state) = event else { throw PairingError.tlsVerificationFailed }
            switch state {
            case .ready:
                return try Self.exporter(connection, alpn: PairingLimits.alpn, label: "EXPORTER-SoftDeck-Pairing-v1")
            case .waiting(.dns(-65570)): throw PairingError.localNetworkUnavailable
            case .waiting(.tls), .failed(.tls): throw PairingError.tlsVerificationFailed
            case .waiting:
                if connection.currentPath?.unsatisfiedReason == .localNetworkDenied {
                    throw PairingError.localNetworkUnavailable
                }
            case .failed: throw PairingError.connectionFailed
            case .cancelled: throw CancellationError()
            default: break
            }
        }
        throw CancellationError()
    }

    static func exporter(_ connection: NWConnection, alpn: String, label: String) throws -> Data {
        guard let meta = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata
        else { throw PairingError.tlsVerificationFailed }
        let metadata = meta.securityProtocolMetadata
        let negotiated: String?
        if #available(macOS 15.5, iOS 18.5, *) {
            if let value = sec_protocol_metadata_copy_negotiated_protocol(metadata) {
                negotiated = String(cString: value)
                free(UnsafeMutableRawPointer(mutating: value))
            } else {
                negotiated = nil
            }
        } else {
            negotiated = sec_protocol_metadata_get_negotiated_protocol(metadata).map { String(cString: $0) }
        }
        guard negotiated == alpn else { throw PairingError.protocolMismatch }
        let material = label.withCString {
            sec_protocol_metadata_create_secret(metadata, label.utf8.count, $0, 32)
        }
        guard let material else { throw PairingError.tlsVerificationFailed }
        let bytes = Data(material as DispatchData)
        guard bytes.count == 32 else { throw PairingError.tlsVerificationFailed }
        return bytes
    }

    func send(_ message: PairingMessage) async throws {
        let payload = try message.encoded()
        var size = UInt32(payload.count).bigEndian
        let prefix = withUnsafeBytes(of: &size) { Data($0) }
        try await withCheckedThrowingContinuation { (result: CheckedContinuation<Void, any Error>) in
            connection.send(content: prefix + payload, completion: .contentProcessed { error in
                if error == nil {
                    result.resume()
                } else {
                    result.resume(throwing: PairingError.connectionFailed)
                }
            })
        }
    }

    func receive() async throws -> PairingMessage {
        let prefix = try await read(bytes: 4)
        let length = prefix.reduce(0) { ($0 << 8) | Int($1) }
        guard (1 ... PairingLimits.messageBytes).contains(length) else { throw PairingError.invalidMessage }
        return try await PairingMessage.decode(read(bytes: length))
    }

    private func read(bytes: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { result in
            connection.receive(minimumIncompleteLength: bytes, maximumLength: bytes) { data, _, _, error in
                guard error == nil, let data, data.count == bytes else {
                    result.resume(throwing: PairingError.connectionFailed)
                    return
                }
                result.resume(returning: data)
            }
        }
    }

    func run<Result: Sendable>(
        timeout: Duration = PairingLimits.lifetime, operation: @escaping @Sendable (Data) async throws -> Result
    ) async throws -> Result {
        defer { connection.cancel() }
        return try await withTaskCancellationHandler {
            try await withThrowingTaskGroup(of: Result.self) { group in
                group.addTask {
                    try await Task.sleep(for: timeout)
                    connection.cancel()
                    throw PairingError.timeout
                }
                group.addTask {
                    let channelBinding = try await open()
                    return try await operation(channelBinding)
                }
                defer {
                    connection.cancel()
                    group.cancelAll()
                }
                guard let result = try await group.next() else { throw PairingError.connectionFailed }
                return result
            }
        } onCancel: {
            connection.cancel()
        }
    }
}

#if os(macOS)
    public struct PairingServerIdentity: Sendable {
        let parameters: NWParameters
        let webSocketTLSParameters: NWParameters
        public let pin: Data

        public init(identity: SecIdentity) throws {
            var certificate: SecCertificate?
            guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate
            else { throw PairingError.tlsIdentityUnavailable }
            let tls = PairingTLSChannel.options()
            guard let local = sec_identity_create(identity) else { throw PairingError.tlsIdentityUnavailable }
            sec_protocol_options_set_local_identity(tls.securityProtocolOptions, local)
            parameters = NWParameters(tls: tls)
            let web = PairingTLSChannel.options(alpn: "http/1.1")
            sec_protocol_options_set_local_identity(web.securityProtocolOptions, local)
            webSocketTLSParameters = NWParameters(tls: web)
            pin = Data(SHA256.hash(data: SecCertificateCopyData(certificate) as Data))
        }

        /// The operator imports a per-Mac TLS identity with this certificate label using Keychain Access.
        public static func provisioned(label: String = "SoftDeck Pairing TLS") throws -> Self {
            // The login Keychain can ignore label filters on identity queries.
            // Select the certificate first, then resolve the matching private key.
            let query: [String: Any] = [
                kSecClass as String: kSecClassCertificate,
                kSecAttrLabel as String: label,
                kSecMatchLimit as String: kSecMatchLimitAll,
                kSecReturnRef as String: true,
            ]
            var found: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
                  let certificates = found as? [AnyObject], certificates.count == 1,
                  let reference = certificates.first, CFGetTypeID(reference) == SecCertificateGetTypeID()
            else { throw PairingError.tlsIdentityUnavailable }

            let certificate = unsafeDowncast(reference, to: SecCertificate.self)
            var identity: SecIdentity?
            guard SecIdentityCreateWithCertificate(nil, certificate, &identity) == errSecSuccess,
                  let identity else { throw PairingError.tlsIdentityUnavailable }
            return try Self(identity: identity)
        }
    }
#endif
