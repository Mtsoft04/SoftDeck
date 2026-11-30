import Foundation
import SoftDeckModels

public struct ControlSessionSummary: Equatable, Identifiable, Sendable {
    public var id: SessionID {
        session.id
    }

    public let session: AuthenticatedSession
    public let deviceName: String
    public let startedAt: Date
    public internal(set) var lastActivity: Date
    public internal(set) var latency: Duration?
    public internal(set) var heartbeatMissed = false
}

public actor ControlSessions {
    private struct Client {
        var session: ControlSessionSummary
        let cancel: @Sendable () -> Void
    }

    private let limit: ControlLimits
    private var active: [UUID: Client] = [:]
    private var sockets: Set<UUID> = []
    private var arrivals: [ContinuousClock.Instant] = []
    private let clock = ContinuousClock()

    public init(limits: ControlLimits = .init()) {
        limit = limits
    }

    public var sessions: [ControlSessionSummary] {
        active.values.map(\.session).sorted { $0.startedAt < $1.startedAt }
    }

    public var pendingCount: Int {
        sockets.count - active.count
    }

    func reportActivity(_ token: UUID) {
        active[token]?.session.lastActivity = Date()
    }

    func reportHeartbeat(_ token: UUID, latency: Duration?) {
        active[token]?.session.latency = latency
        active[token]?.session.heartbeatMissed = latency == nil
        if latency != nil {
            reportActivity(token)
        }
    }

    func reserve() -> UUID? {
        let now = clock.now
        arrivals.removeAll { $0.duration(to: now) >= .seconds(10) }
        guard sockets.count < ControlLimits.transportConnections, arrivals.count < 24 else { return nil }
        arrivals.append(now)
        let token = UUID()
        sockets.insert(token)
        return token
    }

    func authenticate(
        _ token: UUID, session: AuthenticatedSession, name: String, cancel: @escaping @Sendable () -> Void
    ) throws {
        guard sockets.contains(token), active[token] == nil else { throw ControlFailure.sessionClosed }
        guard active.count < limit.authenticatedClients,
              !active.values.contains(where: { $0.session.session.deviceID == session.deviceID })
        else { throw ControlFailure.rateLimited }
        let now = Date()
        let info = ControlSessionSummary(session: session, deviceName: name, startedAt: now, lastActivity: now)
        active[token] = Client(session: info, cancel: cancel)
    }

    func remove(_ token: UUID) {
        active.removeValue(forKey: token)
        sockets.remove(token)
    }

    public func disconnect(_ id: SessionID) {
        guard let token = active.first(where: { $0.value.session.id == id })?.key else { return }
        active[token]?.cancel()
        // Keep the transport slot reserved until its structured task exits.
    }

    public func revoke(_ id: DeviceID) {
        for client in active.values where client.session.session.deviceID == id {
            client.cancel()
        }
    }
}

public struct ControlResources: Sendable {
    public let snapshot: ControlSnapshot
    public let applications: [ControlApplication]?

    public init(snapshot: ControlSnapshot, applications: [ControlApplication]?) {
        self.snapshot = snapshot
        self.applications = applications.map { Array($0.prefix(ControlLimits.inventory)) }
    }
}

public typealias ControlResourceSource = @Sendable () async -> ControlResources

struct ControlPolicy {
    func allows(_ method: ControlMethod) -> Bool {
        switch method {
        case .ping, .systemInfo, .agentStatus, .deviceInfo, .sessionInfo, .disconnect,
             .snapshot, .capabilities, .applications, .permissions, .subscribe, .unsubscribe: true
        default: false
        }
    }

    func allowsEvent(_ value: String?) -> Bool {
        value == ControlEvent.updated.rawValue
    }
}

actor ControlRouter {
    private let session: SessionID
    private let source: ControlResourceSource
    private let studioDeck: (@Sendable () async throws -> ControlStudioDeck)?
    private let executeAudio: (@Sendable (ControlAudioAction) async throws -> Void)?
    private let openResource: (@Sendable (ResourceBinding) async throws -> Void)?
    private let resourceList: (@Sendable () async throws -> [ResourceSummary])?
    private var resourceRequests: [MessageID: ContinuousClock.Instant] = [:]
    private var lastResource: ContinuousClock.Instant?
    private var lastAudio: ContinuousClock.Instant?
    private let policy = ControlPolicy()
    private var latest: ControlRevision?
    private var subscription: UUID?
    private var lastEvent: UInt64?
    private var seen: Set<MessageID> = []
    private var history: [MessageID] = []
    private var times: [ContinuousClock.Instant] = []

    init(
        session: SessionID, source: @escaping ControlResourceSource,
        executeAudio: (@Sendable (ControlAudioAction) async throws -> Void)? = nil,
        studioDeck: (@Sendable () async throws -> ControlStudioDeck)? = nil,
        openResource: (@Sendable (ResourceBinding) async throws -> Void)? = nil,
        resourceList: (@Sendable () async throws -> [ResourceSummary])? = nil
    ) {
        self.session = session
        self.source = source
        self.executeAudio = executeAudio
        self.studioDeck = studioDeck
        self.openResource = openResource
        self.resourceList = resourceList
    }

    func reply(to frame: ControlEnvelope) async throws -> (ControlEnvelope, Bool) {
        guard frame.session == session, case let .request(method, offset, requested, event, audio, resource) = frame.payload
        else { throw ControlFailure.invalidMessage }
        try admit(frame.id)
        if method == ControlMethod.actionExecute.rawValue, let audio, let executeAudio {
            let result = try await runAudio(audio, timestamp: frame.timestamp, execute: executeAudio)
            return (response(result, frame.id), false)
        }
        if method == ControlMethod.resourceList.rawValue {
            guard offset == nil, requested == nil, event == nil, audio == nil, resource == nil, let resourceList else {
                return (ControlEnvelope(.response(.failure(.methodNotSupported)), session: session, replyingTo: frame.id), false)
            }
            let result: ControlResult
            do { result = .resources(try await resourceList()) }
            catch is CancellationError { throw CancellationError() }
            catch { result = .failure((error as? ControlFailure) ?? .internalError) }
            return (response(result, frame.id), false)
        }
        if method == ControlMethod.resourceOpen.rawValue {
            let result = try await runResource(resource, request: frame.id, timestamp: frame.timestamp)
            return (response(result, frame.id), false)
        }
        if method == ControlMethod.studioDeck.rawValue {
            guard offset == nil, requested == nil, event == nil, audio == nil else {
                return (response(.failure(.invalidMessage), frame.id), false)
            }
            let result = try await readStudioDeck()
            return (response(result, frame.id), false)
        }
        guard let route = ControlMethod(rawValue: method), policy.allows(route) else {
            return (response(.failure(.methodNotSupported), frame.id), false)
        }
        let result = try await handle(route, offset: offset, requested: requested, event: event)
        return (response(result, frame.id), route == .disconnect)
    }

    private func runResource(_ binding: ResourceBinding?, request: MessageID, timestamp: Date) async throws -> ControlResult {
        guard let binding, let openResource else { return .failure(.methodNotSupported) }
        guard abs(timestamp.timeIntervalSinceNow) <= 120 else { return .failure(.invalidMessage) }
        let now = ContinuousClock.now
        // A frame timestamp can remain acceptable for four minutes when it was initially in the future.
        resourceRequests = resourceRequests.filter { $0.value.duration(to: now) < .seconds(240) }
        guard resourceRequests[request] == nil else { return .failure(.invalidMessage) }
        if let lastResource, lastResource.duration(to: now) < .milliseconds(350) {
            return .failure(.rateLimited)
        }
        lastResource = now
        resourceRequests[request] = now
        do {
            try await openResource(binding)
            return .success
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as ControlFailure {
            return .failure(failure)
        } catch {
            return .failure(.internalError)
        }
    }

    private func readStudioDeck() async throws -> ControlResult {
        guard let studioDeck else { return .failure(.methodNotSupported) }
        do {
            let snapshot = try await studioDeck()
            try snapshot.validate()
            return .studioDeck(snapshot)
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as ControlFailure {
            return .failure(failure)
        } catch {
            return .failure(.internalError)
        }
    }

    private func runAudio(
        _ action: ControlAudioAction, timestamp: Date,
        execute: @Sendable (ControlAudioAction) async throws -> Void
    ) async throws -> ControlResult {
        guard abs(timestamp.timeIntervalSinceNow) <= 120 else { return .failure(.invalidMessage) }
        let now = ContinuousClock.now
        if let lastAudio, lastAudio.duration(to: now) < .milliseconds(350) {
            return .failure(.rateLimited)
        }
        lastAudio = now
        do {
            try await execute(action)
            return .success
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as ControlFailure {
            return .failure(failure)
        } catch {
            return .failure(.internalError)
        }
    }

    func event() async throws -> ControlEnvelope? {
        guard let id = subscription else { return nil }
        let resources = await source()
        guard id == subscription else { return nil }
        let revision = try refresh(resources.snapshot)
        guard revision.revision != lastEvent else { return nil }
        lastEvent = revision.revision
        return ControlEnvelope(.event(name: .updated, subscription: id, update: revision), session: session)
    }

    private func admit(_ id: MessageID) throws {
        let now = ContinuousClock.now
        times.removeAll { $0.duration(to: now) >= .seconds(1) }
        guard times.count < 20 else { throw ControlFailure.rateLimited }
        guard seen.insert(id).inserted else { throw ControlFailure.invalidMessage }
        times.append(now)
        history.append(id)
        if history.count > 128 {
            seen.remove(history.removeFirst())
        }
    }

    private func handle(
        _ method: ControlMethod, offset: Int?, requested: UUID?, event: String?
    ) async throws -> ControlResult {
        switch method {
        case .ping, .disconnect: return .success
        case .sessionInfo: return .session(session)
        case .subscribe:
            guard policy.allowsEvent(event), subscription == nil else { return .failure(.unauthorized) }
            let id = UUID()
            subscription = id
            lastEvent = latest?.revision
            return .subscription(id)
        case .unsubscribe:
            guard let requested, requested == subscription else { return .failure(.unauthorized) }
            subscription = nil
            return .success
        default:
            let data = await source()
            return try read(method, offset: offset, resources: data)
        }
    }

    private func read(_ method: ControlMethod, offset: Int?, resources: ControlResources) throws -> ControlResult {
        let status = resources.snapshot
        switch method {
        case .systemInfo: return .version(status.appVersion)
        case .agentStatus: return .status(status.lifecycle)
        case .deviceInfo: return .status(status.name)
        case .snapshot: return try .snapshot(refresh(status))
        case .capabilities: return .capabilities(status.capabilities)
        case .permissions:
            return status.permissions.map(ControlResult.permissions) ?? .failure(.unauthorized)
        case .applications:
            guard let applications = resources.applications else { return .failure(.unauthorized) }
            let start = offset ?? 0
            guard (0 ... applications.count).contains(start) else { return .failure(.invalidMessage) }
            let end = min(applications.count, start + ControlLimits.applicationPage)
            return .applications(Array(applications[start ..< end]), next: end < applications.count ? end : nil)
        default: return .failure(.methodNotSupported)
        }
    }

    private func refresh(_ snapshot: ControlSnapshot) throws -> ControlRevision {
        try snapshot.validate()
        if let latest, latest.snapshot == snapshot {
            return latest
        }
        let next = (latest?.revision ?? 0) + 1
        let value = ControlRevision(revision: next, time: Date(), snapshot: snapshot)
        latest = value
        return value
    }

    private func response(_ result: ControlResult, _ id: MessageID) -> ControlEnvelope {
        ControlEnvelope(.response(result), session: session, replyingTo: id)
    }
}

actor ControlOutput {
    private let wire: any ControlWire
    private var writes = 0

    init(wire: any ControlWire) {
        self.wire = wire
    }

    func send(_ message: ControlEnvelope) async throws {
        guard writes < ControlLimits.writes else { throw ControlFailure.queueFull }
        writes += 1
        defer { writes -= 1 }
        let bytes = try message.encode()
        try await ControlDeadline.run(.seconds(5), failure: .connectionTimeout, onTimeout: wire.abort) { [wire] in
            try await wire.send(bytes)
        }
    }
}
