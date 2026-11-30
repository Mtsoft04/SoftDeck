import Foundation
import SoftDeckModels

public enum ControlFailure: String, Codable, Error, Sendable {
    case networkUnavailable, endpointNotFound, connectionRefused, connectionTimeout, tlsVerificationFailed
    case authenticationFailed, authenticationTimeout, deviceNotTrusted, deviceRevoked, identityMismatch
    case protocolMismatch, invalidMessage, messageTooLarge, methodNotSupported, unauthorized, requestTimeout
    case rateLimited, queueFull, sessionClosed, syncFailed, internalError, audioUnavailable
    case resourceNotFound, resourceChanged, resourceUnsupported, resourceApprovalRequired, resourceLaunchFailed

    public var mayReconnect: Bool {
        switch self {
        case .networkUnavailable, .endpointNotFound, .connectionRefused, .connectionTimeout,
             .requestTimeout, .sessionClosed, .syncFailed: true
        default: false
        }
    }
}

public struct ControlLimits: Sendable {
    public static let messageBytes = 65536
    public static let requests = 16
    public static let writes = 8
    public static let applicationPage = 32
    public static let inventory = 256
    public static let transportConnections = 8
    public let authenticatedClients: Int

    public init(authenticatedClients: Int = 5) {
        self.authenticatedClients = min(max(authenticatedClients, 1), 5)
    }
}

public enum ControlMethod: String, Codable, Sendable {
    case ping = "system.ping"
    case systemInfo = "system.info"
    case agentStatus = "agent.status"
    case deviceInfo = "device.info"
    case sessionInfo = "session.info"
    case disconnect = "session.disconnect"
    case snapshot = "sync.snapshot"
    case studioDeck = "config.deck.get"
    case capabilities = "capabilities.list"
    case applications = "applications.list"
    case permissions = "permissions.list"
    case subscribe = "events.subscribe"
    case unsubscribe = "events.unsubscribe"
    case resourceList = "resource.list"
    case resourceOpen = "resource.open"
    case actionExecute = "action.execute"
    case actionCancel = "action.cancel"
    case actionStatus = "action.status"
}

public enum ControlAudioAction: String, Codable, CaseIterable, Sendable {
    case volumeUp = "volume-up"
    case volumeDown = "volume-down"
    case mute, unmute

    public var bindingID: String {
        "softdeck.audio." + rawValue
    }

    public init?(bindingID: String) {
        guard let action = Self.allCases.first(where: { $0.bindingID == bindingID }) else { return nil }
        self = action
    }
}

public enum ControlEvent: String, Codable, Sendable {
    case updated = "sync.updated"
}

public struct ControlApplication: Codable, Equatable, Sendable {
    public let name: String
    public let bundleIdentifier: String

    public init(name: String, bundleIdentifier: String) {
        self.name = String(name.prefix(96))
        self.bundleIdentifier = String(bundleIdentifier.prefix(160))
    }
}

public struct ControlCapability: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let implementation: String
    public let availability: String
    public let requiredPermission: String?
    public let schemaVersion: Int

    public init(
        id: String, name: String, category: String, implementation: String,
        availability: String, requiredPermission: String?, schemaVersion: Int
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.implementation = implementation
        self.availability = availability
        self.requiredPermission = requiredPermission
        self.schemaVersion = schemaVersion
    }
}

public struct ControlPermission: Codable, Equatable, Sendable {
    public let id: String
    public let status: String

    public init(id: String, status: String) {
        self.id = id
        self.status = status
    }
}

public struct ControlSnapshot: Codable, Equatable, Sendable {
    public let name: String
    public let appVersion: String
    public let lifecycle: String
    public let capabilities: [ControlCapability]
    public let applicationCount: Int?
    public let permissions: [ControlPermission]?
    public let activeApplication: String?

    public init(
        name: String, appVersion: String, lifecycle: String,
        capabilities: [ControlCapability], applicationCount: Int?, permissions: [ControlPermission]?,
        activeApplication: String? = nil
    ) {
        self.name = name
        self.appVersion = appVersion
        self.lifecycle = lifecycle
        self.capabilities = capabilities
        self.applicationCount = applicationCount
        self.permissions = permissions
        self.activeApplication = activeApplication
    }

    func validate() throws {
        guard activeApplication.map(ProfileSwitchRule.validBundleID) ?? true,
              name.utf8.count <= 160, appVersion.utf8.count <= 64, lifecycle.utf8.count <= 48,
              capabilities.count <= 32, (permissions?.count ?? 0) <= 16,
              applicationCount.map({ (0 ... ControlLimits.inventory).contains($0) }) ?? true
        else { throw ControlFailure.invalidMessage }
        for cap in capabilities {
            let metadata = [
                cap.id, cap.name, cap.category, cap.implementation, cap.availability, cap.requiredPermission,
            ]
            .compactMap(\.self)
            guard metadata.allSatisfy({ $0.utf8.count <= 160 }), (1 ... 100).contains(cap.schemaVersion)
            else { throw ControlFailure.invalidMessage }
        }
        guard permissions?.allSatisfy({ $0.id.utf8.count <= 80 && $0.status.utf8.count <= 80 }) ?? true
        else { throw ControlFailure.invalidMessage }
    }
}

public struct ControlRevision: Codable, Equatable, Sendable {
    public let revision: UInt64
    public let time: Date
    public let snapshot: ControlSnapshot

    public init(revision: UInt64, time: Date, snapshot: ControlSnapshot) {
        self.revision = revision
        self.time = time
        self.snapshot = snapshot
    }

    public var withoutApplicationContext: Self {
        guard snapshot.activeApplication != nil else { return self }
        let publicSnapshot = ControlSnapshot(
            name: snapshot.name, appVersion: snapshot.appVersion, lifecycle: snapshot.lifecycle,
            capabilities: snapshot.capabilities, applicationCount: snapshot.applicationCount,
            permissions: snapshot.permissions
        )
        return Self(revision: revision, time: time, snapshot: publicSnapshot)
    }

    public func follows(_ current: ControlRevision) -> Bool {
        current.revision < UInt64.max && revision == current.revision + 1
    }
}

public struct ControlStudioDeck: Codable, Equatable, Sendable {
    public static let maximumBytes = 40 * 1024
    public let schema: Int
    public let deck: DeckID
    public let revision: Int
    public let document: Data

    public init(deck: DeckID, revision: Int, document: Data) throws {
        schema = 1
        self.deck = deck
        self.revision = revision
        self.document = document
        try validate()
    }

    func validate() throws {
        guard schema == 1, revision >= 0, !document.isEmpty else { throw ControlFailure.invalidMessage }
        guard document.count <= Self.maximumBytes else { throw ControlFailure.messageTooLarge }
    }
}

public enum ControlResult: Codable, Equatable, Sendable {
    case success
    case version(String)
    case status(String)
    case session(SessionID)
    case snapshot(ControlRevision)
    case studioDeck(ControlStudioDeck)
    case resources([ResourceSummary])
    case capabilities([ControlCapability])
    case permissions([ControlPermission])
    case applications([ControlApplication], next: Int?)
    case subscription(UUID)
    case failure(ControlFailure)
}

enum ControlPayload: Codable, Sendable {
    case hello(device: DeviceID)
    case challenge(agent: DeviceID, nonce: Data, signature: Data)
    case proof(signature: Data)
    case authenticated(signature: Data)
    case request(method: String, offset: Int?, subscription: UUID?, event: String?, audio: ControlAudioAction? = nil, resource: ResourceBinding? = nil)
    case response(ControlResult)
    case event(name: ControlEvent, subscription: UUID, update: ControlRevision)

    func validate() throws {
        switch self {
        case let .challenge(_, nonce, signature):
            guard nonce.count == 32, signature.count == 64 else { throw ControlFailure.invalidMessage }
        case let .proof(signature), let .authenticated(signature):
            guard signature.count == 64 else { throw ControlFailure.invalidMessage }
        case let .request(method, offset, subscription, event, audio, resource):
            guard !method.isEmpty, method.utf8.count <= 80, (event?.utf8.count ?? 0) <= 80,
                  offset.map({ (0 ... ControlLimits.inventory).contains($0) }) ?? true
            else { throw ControlFailure.invalidMessage }
            let validAudio = method == ControlMethod.actionExecute.rawValue && offset == nil
                && subscription == nil && event == nil
            let validResource = method == ControlMethod.resourceOpen.rawValue && offset == nil
                && subscription == nil && event == nil && audio == nil
            guard (audio == nil || validAudio), validResource == (resource != nil)
            else { throw ControlFailure.invalidMessage }
        case let .event(_, _, value): try value.validate()
        case let .response(result): try result.validate()
        case .hello: break
        }
    }
}

private extension ControlRevision {
    func validate() throws {
        guard revision > 0, ProtocolCodec.validTimestamp(time) else { throw ControlFailure.invalidMessage }
        try snapshot.validate()
    }
}

private extension ControlResult {
    func validate() throws {
        switch self {
        case let .snapshot(value): try value.validate()
        case let .studioDeck(value): try value.validate()
        case let .resources(entries):
            guard entries.count <= 128, Set(entries.map(\.id)).count == entries.count,
                  entries.allSatisfy({
                      (1 ... 120).contains($0.name.utf8.count)
                          && !$0.name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                          && !$0.modes.isEmpty && Set($0.modes).count == $0.modes.count && $0.modes.count <= 3
                  })
            else { throw ControlFailure.invalidMessage }
        case let .applications(apps, next):
            guard apps.count <= ControlLimits.applicationPage,
                  next.map({ (1 ... ControlLimits.inventory).contains($0) }) ?? true,
                  apps.allSatisfy({ $0.name.utf8.count <= 384 && $0.bundleIdentifier.utf8.count <= 640 })
            else { throw ControlFailure.invalidMessage }
        case let .version(text), let .status(text):
            guard text.utf8.count <= 160 else { throw ControlFailure.invalidMessage }
        case let .permissions(values):
            guard values.count <= 16, values.allSatisfy({ $0.id.utf8.count <= 80 && $0.status.utf8.count <= 80 })
            else { throw ControlFailure.invalidMessage }
        case let .capabilities(values):
            try ControlSnapshot(name: "", appVersion: "", lifecycle: "", capabilities: values,
                                applicationCount: nil, permissions: nil).validate()
        default: break
        }
    }
}

struct ControlEnvelope: Codable, Sendable {
    let version: ProtocolVersion
    let id: MessageID
    let correlationID: MessageID?
    let session: SessionID?
    let timestamp: Date
    let payload: ControlPayload

    init(_ payload: ControlPayload, session: SessionID? = nil, replyingTo: MessageID? = nil) {
        version = ProtocolCodec.currentVersion
        id = MessageID()
        correlationID = replyingTo
        self.session = session
        timestamp = Date()
        self.payload = payload
    }

    func encode() throws -> Data {
        try validate()
        let data = try JSONEncoder().encode(self)
        guard data.count <= ControlLimits.messageBytes else { throw ControlFailure.messageTooLarge }
        return data
    }

    static func decode(_ data: Data) throws -> Self {
        guard (1 ... ControlLimits.messageBytes).contains(data.count) else { throw ControlFailure.messageTooLarge }
        guard let value = try? JSONDecoder().decode(Self.self, from: data) else { throw ControlFailure.invalidMessage }
        try value.validate()
        return value
    }

    private func validate() throws {
        guard version == ProtocolCodec.currentVersion else { throw ControlFailure.protocolMismatch }
        guard ProtocolCodec.validTimestamp(timestamp), id != correlationID else { throw ControlFailure.invalidMessage }
        switch payload {
        case .hello:
            guard session == nil, correlationID == nil else { throw ControlFailure.invalidMessage }
        case .response:
            guard session != nil, correlationID != nil else { throw ControlFailure.invalidMessage }
        default:
            guard session != nil, correlationID == nil else { throw ControlFailure.invalidMessage }
        }
        try payload.validate()
    }
}
