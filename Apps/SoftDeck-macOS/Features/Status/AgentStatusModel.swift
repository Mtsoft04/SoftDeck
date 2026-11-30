import Foundation
import Observation
import SoftDeckCore
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity

enum AgentDestination: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case devices = "Devices"
    case applications = "Applications"
    case permissions = "Permissions"
    case capabilities = "Capabilities"
    case diagnostics = "Diagnostics"
    case logs = "Logs"
    case settings = "Settings"

    var id: Self {
        self
    }

    var symbol: String {
        switch self {
        case .overview: "rectangle.grid.2x2"
        case .devices: "desktopcomputer"
        case .applications: "app"
        case .permissions: "lock.shield"
        case .capabilities: "bolt"
        case .diagnostics: "stethoscope"
        case .logs: "list.bullet.rectangle"
        case .settings: "gearshape"
        }
    }
}

@MainActor
@Observable
final class AgentRouter {
    static let dashboard = "agent-dashboard"
    static let studio = "agent-studio"
    var destination: AgentDestination? = .overview
}

@MainActor
@Observable
final class AgentBootstrapper {
    enum Phase { case idle, loading, ready, failed }

    private(set) var phase = Phase.idle

    func begin() -> Bool {
        guard phase == .idle || phase == .failed else { return false }
        phase = .loading
        return true
    }

    func complete(_ phase: Phase) {
        self.phase = phase
    }
}

@MainActor
@Observable
final class AgentState {
    let dependencies: AgentDependencies
    let lifecycle: AgentLifecycle
    let bootstrapper = AgentBootstrapper()
    let system = SystemInformation()
    let desktopResources: DesktopResources
    let studio: StudioController
    let pairing: AgentPairingModel
    let securityStorage: any SecureStorage
    let localActions: LocalAgentActions
    let control: AgentControlModel
    let icons = ApplicationIcons()
    private let applyDockPolicy: (Bool) -> Bool

    private(set) var localState: AgentLocalState?
    private(set) var permissionStatus: [AgentPermission: AgentPermissionStatus] = [:]
    private(set) var loginStatus = LoginRegistration.unavailable
    private(set) var knownDevices: [Device] = []
    private(set) var knownTrust: [DeviceID: DeviceTrust] = [:]
    private(set) var deviceReadFailed = false
    private(set) var loginBusy = false
    private(set) var settingsError: String?

    var configuration: AppConfiguration {
        dependencies.configuration
    }

    var registry: ApplicationRegistryService {
        dependencies.registry
    }

    var log: AgentLog {
        dependencies.log
    }

    var status: AgentLifecycleState {
        lifecycle.state
    }

    var connectedDeviceCount: Int {
        control.sessions.count
    }

    init(
        dependencies: AgentDependencies, isolatedStorage: Bool = false,
        applyDockPolicy: @escaping (Bool) -> Bool
    ) {
        self.dependencies = dependencies
        let isolated = AgentDependencies.uiTestToken != nil || isolatedStorage
        let storage: any SecureStorage = isolated ? UnavailableSecureStorage() : KeychainSecureStorage()
        securityStorage = storage
        pairing = AgentPairingModel(storage: storage)
        desktopResources = DesktopResources(defaults: dependencies.store.defaults)
        studio = StudioController(allowsDailyBackups: !isolated)
        localActions = LocalAgentActions(defaults: dependencies.store.defaults)
        control = AgentControlModel(defaults: dependencies.store.defaults)
        self.applyDockPolicy = applyDockPolicy
        lifecycle = AgentLifecycle(services: [.init(service: dependencies.registry, required: false)])
    }

    func bootstrap() async {
        guard bootstrapper.begin() else { return }
        do {
            let state = try restoreSettings()
            localState = state
            applyPreferences(state.preferences)
            log.record(.started)
            refreshPermissions()
            refreshLogin()
            await refreshDevices()
            try Task.checkCancellation()
            await lifecycle.start()
            try Task.checkCancellation()
            bootstrapper.complete(.ready)
            logLifecycle()
        } catch is CancellationError {
            bootstrapper.complete(.idle)
        } catch {
            bootstrapper.complete(.failed)
            log.record(.bootstrapFailed)
        }
    }

    var identity: AgentIdentityMetadata? {
        guard let local = localState else { return nil }
        let device = DeviceInfo(id: local.identity.id, name: local.preferences.displayName, platform: .macOS)
        return AgentIdentityMetadata(device: device, appVersion: configuration.version,
                                     protocolVersion: ProtocolCodec.currentVersion, createdAt: local.identity.createdAt)
    }

    private func restoreSettings() throws -> AgentLocalState {
        if let saved = try dependencies.store.load() {
            return saved
        }
        let preferences = AgentPreferences(
            displayName: configuration.displayName, appearance: dependencies.theme.mode,
            logLevel: configuration.logLevel.rawValue, recordsDiagnostics: configuration.features.diagnosticsEnabled
        )
        let identity = AgentIdentity(id: dependencies.identifiers.next(), createdAt: dependencies.clock.now())
        let state = AgentLocalState(version: 1, identity: identity, preferences: preferences)
        try dependencies.store.save(state)
        return state
    }

    func updateSettings(_ preferences: AgentPreferences) -> Bool {
        guard var state = localState else { return false }
        settingsError = nil
        do {
            state.preferences = try preferences.validated()
            try dependencies.store.save(state)
            localState = state
            applyPreferences(state.preferences)
            log.record(.settingsSaved)
            return true
        } catch {
            settingsError = "Enter a valid name and try saving again."
            log.record(.settingsFailed)
            return false
        }
    }

    private func applyPreferences(_ preferences: AgentPreferences) {
        dependencies.theme.mode = preferences.appearance
        if let level = LogLevel(rawValue: preferences.logLevel) {
            log.level = level
        }
        log.retainsEntries = preferences.recordsDiagnostics
        if !preferences.recordsDiagnostics {
            log.clear()
        }
        if !applyDockPolicy(preferences.showsDockIcon) {
            settingsError = "macOS could not change Dock visibility."
        }
    }

    func refreshPermissions() {
        permissionStatus = Dictionary(uniqueKeysWithValues: AgentPermission.allCases.map {
            ($0, dependencies.permissions.check($0))
        })
        log.record(.permissionsRefreshed)
    }

    func requestPermission(_ permission: AgentPermission) {
        guard permission != .automation, permissionStatus[permission] != .granted else { return }
        dependencies.permissions.request(permission)
        refreshPermissions()
    }

    func refreshLogin() {
        loginStatus = dependencies.login.status
    }

    func changeLogin(_ enabled: Bool) async {
        guard !loginBusy else { return }
        loginBusy = true
        settingsError = nil
        defer {
            refreshLogin()
            loginBusy = false
        }
        do { try await dependencies.login.setEnabled(enabled) } catch {
            settingsError = "macOS could not change the login item. Review Login Items in System Settings."
            log.record(.loginFailed)
        }
    }

    func refreshDevices() async {
        do {
            let devices = try await dependencies.devices.knownDevices()
            var trust: [DeviceID: DeviceTrust] = [:]
            for device in devices {
                trust[device.id] = try await dependencies.trust.trust(for: device.id)
            }
            try Task.checkCancellation()
            knownDevices = devices
            knownTrust = trust
            deviceReadFailed = false
        } catch is CancellationError {
            return
        } catch {
            deviceReadFailed = true
        }
    }

    func refreshApplications() async {
        guard status.isRunning, !registry.isRefreshing else { return }
        do {
            try await registry.refresh()
            log.record(.applicationsRefreshed)
        } catch is CancellationError {
            return
        } catch {
            log.record(.applicationsFailed)
        }
    }

    func start() async {
        guard bootstrapper.phase == .ready, !status.isRunning, !status.isTransitioning else { return }
        await lifecycle.start()
        logLifecycle()
    }

    func stop() {
        guard status != .stopped, !status.isTransitioning else { return }
        pairing.stop()
        control.stop()
        localActions.stop()
        lifecycle.stop()
        log.record(.agentStopped)
    }

    func restart() async {
        guard bootstrapper.phase == .ready, !status.isTransitioning else { return }
        pairing.stop()
        control.stop()
        localActions.stop()
        await lifecycle.restart()
        logLifecycle()
    }

    private func logLifecycle() {
        switch status {
        case .running: log.record(.agentStarted)
        case .degraded, .failed: log.record(.registryUnavailable)
        default: break
        }
    }

    func capability(_ capability: AgentCapability) -> CapabilityAvailability {
        capability.availability(applicationHealth: registry.health, permissions: permissionStatus)
    }

    var availableCapabilities: Int {
        AgentCapability.allCases.filter { capability($0) == .available }.count
    }
}

extension AgentState {
    func emergencyStop() {
        guard !localActions.stopped else { return }
        localActions.stop()
        log.record(.emergencyStop)
    }

    var diagnostics: [AgentDiagnosticCheck] {
        let bootstrapHealth: AgentServiceHealth = switch bootstrapper.phase {
        case .ready: .healthy
        case .failed: .failed
        default: .idle
        }
        let lifecycleHealth: AgentServiceHealth = switch status {
        case .running: .healthy
        case .degraded: .warning
        case .failed: .failed
        default: .idle
        }
        let verified = permissionStatus.filter { $0.key != .automation }
        let permissionHealth: AgentServiceHealth = if verified.isEmpty {
            .idle
        } else {
            verified.values.allSatisfy { $0 == .granted } ? .healthy : .warning
        }
        return [
            .init(id: .lifecycle, health: lifecycleHealth),
            .init(id: .bootstrap, health: bootstrapHealth),
            .init(id: .storage, health: bootstrapHealth),
            .init(id: .permissions, health: permissionHealth),
            .init(id: .applications, health: registry.health),
            .init(id: .capabilities, health: availableCapabilities > 0 ? .healthy : .unavailable),
            .init(id: .launchAtLogin, health: loginHealth),
            .init(id: .connection, health: control.serviceHealth),
            .init(id: .pairing, health: pairing.port != nil ? .healthy : .unavailable),
            .init(id: .appVersion, health: configuration.version.version == "Unknown" ? .warning : .healthy),
            .init(id: .system, health: .healthy),
        ]
    }

    private var loginHealth: AgentServiceHealth {
        switch loginStatus {
        case .enabled, .disabled: .healthy
        case .approvalRequired: .warning
        case .unavailable: .unavailable
        }
    }
}

extension AgentState {
    func studioSnapshot(_ session: AuthenticatedSession) throws -> ControlStudioDeck {
        try studio.sharedSnapshot(for: session, sessions: control.sessions)
    }
}
