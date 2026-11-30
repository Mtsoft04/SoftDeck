import AppKit
import Observation
import OSLog
import SoftDeckModels
import SoftDeckNetworking
import SwiftUI

@MainActor
@Observable
final class AgentControlModel {
    private let defaults: UserDefaults
    private var worker: Task<Void, Never>?
    private var runID: UUID?
    private var registry: ControlSessions?
    private let logger = Logger(subsystem: "com.softmanh.softdeck.agent", category: "control")

    private(set) var port: UInt16?
    private(set) var resourceGrants: Set<SessionID> = []
    private(set) var audioGrants: Set<SessionID> = []
    private(set) var applicationGrants: Set<SessionID> = []
    private var applicationObserver: (any NSObjectProtocol)?
    private var activeApplication: String?
    private(set) var sessions: [ControlSessionSummary] = []
    private(set) var pending = 0
    private(set) var failure: ControlFailure?
    var sharesMetadata: Bool {
        didSet { defaults.set(sharesMetadata, forKey: "softdeck.control.metadata") }
    }

    var maximumClients: Int {
        didSet { defaults.set(maximumClients, forKey: "softdeck.control.maximum") }
    }

    var running: Bool {
        runID != nil
    }

    var serviceHealth: AgentServiceHealth {
        if port != nil {
            return .healthy
        }
        return failure == nil ? .unavailable : .failed
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        sharesMetadata = defaults.bool(forKey: "softdeck.control.metadata")
        let saved = defaults.integer(forKey: "softdeck.control.maximum")
        maximumClients = (1 ... 5).contains(saved) ? saved : 5
    }

    func start(_ state: AgentState) {
        guard !running, state.configuration.environment != .production, state.status.isRunning,
              let identity = state.identity else { return }
        let run = UUID()
        let registry = ControlSessions(limits: .init(authenticatedClients: maximumClients))
        runID = run
        self.registry = registry
        failure = nil
        worker = Task { [weak self, weak state] in
            guard let self, let state else { return }
            do {
                let serverIdentity = try PairingServerIdentity.provisioned()
                let config = try await makeConfiguration(state: state, identity: identity, server: serverIdentity)
                let server = ControlServer(configuration: config, sessions: registry)
                try await server.run { [weak self, weak state] update in
                    await self?.apply(update, run: run, studio: state?.studio)
                }
            } catch is CancellationError {
                return
            } catch {
                if runID == run {
                    let code = (error as? ControlFailure) ?? .tlsVerificationFailed
                    failure = code
                    logger.notice("Control service ended: \(code.rawValue, privacy: .public)")
                }
            }
            if runID == run {
                stop()
            }
        }
    }

    private func makeConfiguration(
        state: AgentState, identity: AgentIdentityMetadata, server: PairingServerIdentity
    ) async throws -> ControlServer.Configuration {
        let version = identity.appVersion.version
        let local = try await state.pairing.controlIdentity(device: identity.device, version: version)
        try Task.checkCancellation()
        return ControlServer.Configuration(
            serverIdentity: server, local: local, trust: state.pairing.trust,
            audio: { [weak state] context, action in
                guard let state else { throw ControlFailure.unauthorized }
                try await state.localActions.performRemoteAudio(action, context: context, on: state)
            },
            resource: { [weak state] context, binding in
                guard let state else { throw ControlFailure.unauthorized }
                try await state.localActions.performRemoteResource(binding, context: context, on: state)
            },
            resourceList: { [weak state] session in
                guard let state else { throw ControlFailure.unauthorized }
                return try await state.sharedResources(for: session)
            },
            studioDeck: { [weak state] session in
                guard let state else { throw ControlFailure.unauthorized }
                return try await state.studioSnapshot(session)
            },
            sessionResources: { [weak state] session in
                guard let state else { return Self.emptyResources }
                return await state.controlResources(session: session)
            },
            resources: { [weak state] in await state?.controlResources() ?? Self.emptyResources }
        )
    }

    private nonisolated static let emptyResources = ControlResources(snapshot: .init(
        name: "SoftDeck Agent", appVersion: "", lifecycle: "Unavailable",
        capabilities: [], applicationCount: nil, permissions: nil
    ), applications: nil)

    func stop() {
        runID = nil
        worker?.cancel()
        worker = nil
        registry = nil
        port = nil
        sessions = []
        audioGrants.removeAll()
        resourceGrants.removeAll()
        applicationGrants.removeAll()
        updateApplicationObservation()
        pending = 0
    }

    func setAudioGrant(_ allow: Bool, for id: SessionID) {
        if allow {
            guard sessions.contains(where: { $0.id == id }) else { return }
            audioGrants.insert(id)
        } else {
            audioGrants.remove(id)
        }
    }

    func setResourceGrant(_ allow: Bool, for id: SessionID) {
        if allow, sessions.contains(where: { $0.id == id }) {
            resourceGrants.insert(id)
        } else {
            resourceGrants.remove(id)
        }
    }

    func permitsResources(_ session: AuthenticatedSession) -> Bool {
        resourceGrants.contains(session.id) && sessions.contains { $0.session == session }
    }

    func permitsAudio(_ session: AuthenticatedSession) -> Bool {
        audioGrants.contains(session.id) && sessions.contains { $0.session == session }
    }

    func setApplicationGrant(_ allow: Bool, for id: SessionID) {
        if allow {
            guard sessions.contains(where: { $0.id == id }) else { return }
            applicationGrants.insert(id)
        } else {
            applicationGrants.remove(id)
        }
        updateApplicationObservation()
    }

    func sharedApplication(for session: AuthenticatedSession?) -> String? {
        guard let session, applicationGrants.contains(session.id),
              sessions.contains(where: { $0.session == session }) else { return nil }
        return activeApplication
    }

    private func updateApplicationObservation() {
        let center = NSWorkspace.shared.notificationCenter
        if applicationGrants.isEmpty {
            if let applicationObserver {
                center.removeObserver(applicationObserver)
            }
            applicationObserver = nil
            activeApplication = nil
        } else if applicationObserver == nil {
            refreshActiveApplication()
            applicationObserver = center.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.refreshActiveApplication() }
            }
        }
    }

    private func refreshActiveApplication() {
        guard !applicationGrants.isEmpty else { return }
        let identifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        activeApplication = identifier.flatMap { ProfileSwitchRule.validBundleID($0) ? $0 : nil }
    }

    func disconnect(_ id: SessionID) async {
        audioGrants.remove(id)
        resourceGrants.remove(id)
        setApplicationGrant(false, for: id)
        await registry?.disconnect(id)
    }

    func revoke(_ id: DeviceID) async {
        audioGrants.subtract(sessions.filter { $0.session.deviceID == id }.map(\.id))
        resourceGrants.subtract(sessions.filter { $0.session.deviceID == id }.map(\.id))
        applicationGrants.subtract(sessions.filter { $0.session.deviceID == id }.map(\.id))
        updateApplicationObservation()
        await registry?.revoke(id)
    }

    private func apply(_ update: ControlServerUpdate, run: UUID, studio: StudioController?) {
        guard runID == run else { return }
        apply(update, run: run)
        if case let .sessions(active, _) = update {
            studio?.retainSessions(Set(active.map(\.id)))
        }
    }

    private func apply(_ update: ControlServerUpdate, run: UUID) {
        guard runID == run else { return }
        switch update {
        case let .ready(port): self.port = port
        case let .sessions(sessions, pending):
            self.sessions = sessions
            let activeIDs = sessions.map(\.id)
            audioGrants.formIntersection(activeIDs)
            resourceGrants.formIntersection(activeIDs)
            applicationGrants.formIntersection(activeIDs)
            updateApplicationObservation()
            self.pending = pending
        }
    }
}

extension AgentState {
    func controlResources(session: AuthenticatedSession? = nil) -> ControlResources {
        let share = control.sharesMetadata
        let apps = share ? controlApplications() : nil
        let permissions = share ? permissionStatus.map {
            ControlPermission(id: $0.key.rawValue, status: $0.value.rawValue)
        }.sorted { $0.id < $1.id } : nil
        let capabilities = AgentCapability.allCases.map { entry in
            let available = share || entry.permission == nil ? capability(entry) : .planned
            return ControlCapability(id: entry.id, name: entry.rawValue, category: entry.category.rawValue,
                                     implementation: entry.implementation, availability: available.rawValue,
                                     requiredPermission: entry.permission?.rawValue, schemaVersion: entry.schemaVersion)
        }
        let application = control.sharedApplication(for: session)
        let snapshot = ControlSnapshot(name: identity?.device.name ?? configuration.displayName,
                                       appVersion: configuration.version.version, lifecycle: status.rawValue,
                                       capabilities: capabilities, applicationCount: apps?.count,
                                       permissions: permissions, activeApplication: application)
        return ControlResources(snapshot: snapshot, applications: apps)
    }

    private func controlApplications() -> [ControlApplication] {
        var seen: Set<String> = []
        var entries: [ControlApplication] = []
        for app in registry.catalog.applications {
            guard let id = app.bundleIdentifier, !id.isEmpty, id.utf8.count <= 255,
                  !app.name.isEmpty, app.name.utf8.count <= 160, seen.insert(id.lowercased()).inserted else { continue }
            entries.append(.init(name: app.name, bundleIdentifier: id))
            if entries.count == ControlLimits.inventory {
                break
            }
        }
        return entries.sorted { $0.bundleIdentifier < $1.bundleIdentifier }
    }
}

struct AgentControlSection: View {
    let state: AgentState

    var body: some View {
        let control = state.control
        Section(agentText("Control connections")) {
            if state.configuration.environment == .production {
                Text(agentText("Control service unavailable in Production"))
            } else {
                AgentControlPreferences(control: control)
                if control.running {
                    Button(agentText("Stop Control Service")) { control.stop() }
                } else {
                    Button(agentText("Start Control Service")) { control.start(state) }
                        .disabled(!state.status.isRunning)
                        .accessibilityIdentifier("control-start")
                }
                if let port = control.port {
                    LabeledContent(agentText("Control port"), value: port.formatted(.number.grouping(.never)))
                }
                LabeledContent(agentText("Pending authentication"), value: control.pending.formatted())
                if let failure = control.failure {
                    Text(agentText("control.error.\(failure.rawValue)"))
                }
            }
            LabeledContent(agentText("Active sessions"), value: control.sessions.count.formatted())
                .accessibilityIdentifier("control-sessions")
            ForEach(control.sessions) { session in
                DisclosureGroup(session.deviceName) {
                    LabeledContent(agentText("Platform"), value: "iOS / iPadOS")
                    LabeledContent(agentText("Connected since"), value: session.startedAt.formatted())
                    LabeledContent(agentText("Last activity"), value: session.lastActivity.formatted())
                    if let latency = session.latency {
                        let timing = latency.formatted(.units(allowed: [.milliseconds]))
                        LabeledContent(agentText("Measured latency"), value: timing)
                    }
                    TimelineView(.periodic(from: session.startedAt, by: 30)) { context in
                        let elapsed = Duration.seconds(max(0, context.date.timeIntervalSince(session.startedAt)))
                        LabeledContent(agentText("Connection duration"), value: elapsed.formatted())
                    }
                    let health = session.heartbeatMissed ? "Heartbeat delayed" :
                        (session.latency == nil ? "Checking connection health" : "Connection verified")
                    LabeledContent(agentText("Network health"), value: agentText(health))
                    let scope = control.sharesMetadata ?
                        "Read-only Agent status and metadata" : "Read-only Agent status"
                    LabeledContent(agentText("Metadata access"), value: agentText(scope))
                    Toggle(agentText("Allow opening approved resources for this session"), isOn: Binding(
                        get: { control.resourceGrants.contains(session.id) },
                        set: { control.setResourceGrant($0, for: session.id) }
                    ))
                    Toggle(agentText("Allow audio commands for this session"), isOn: Binding(
                        get: { control.audioGrants.contains(session.id) },
                        set: { control.setAudioGrant($0, for: session.id) }
                    ))
                    Toggle(agentText("Share active app for this session"), isOn: Binding(
                        get: { control.applicationGrants.contains(session.id) },
                        set: { control.setApplicationGrant($0, for: session.id) }
                    ))
                    Button(agentText("Disconnect"), role: .destructive) {
                        Task { await control.disconnect(session.id) }
                    }
                }
            }
        }
    }
}

struct AgentControlPreferences: View {
    @Bindable var control: AgentControlModel

    var body: some View {
        Toggle(agentText("Share installed apps and permission status"), isOn: $control.sharesMetadata)
            .disabled(control.running)
        Stepper(value: $control.maximumClients, in: 1 ... 5) {
            LabeledContent(agentText("Maximum clients"), value: control.maximumClients.formatted())
        }
        .disabled(control.running)
    }
}

@MainActor
private extension AgentState {
    func sharedResources(for session: AuthenticatedSession) throws -> [ResourceSummary] {
        guard status.isRunning, !localActions.stopped, control.permitsResources(session),
              let owner = identity?.device.id else { throw ControlFailure.unauthorized }
        return desktopResources.summaries(owner: owner)
    }
}
