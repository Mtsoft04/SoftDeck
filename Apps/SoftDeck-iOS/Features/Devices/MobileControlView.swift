import Foundation
import Network
import Observation
import OSLog
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SwiftUI

@MainActor
@Observable
final class MobileControlModel {
    enum Phase: String {
        case disconnected = "Disconnected"
        case discovering = "Discovering"
        case connecting = "Connecting"
        case authenticating = "Authenticating"
        case synchronizing = "Synchronizing"
        case connected = "Connected"
        case reconnecting = "Reconnecting"
        case disconnecting = "Disconnecting"
        case failed = "Connection failed"
        case revoked = "Trust revoked"
    }

    private let dependencies: AppDependencies
    private let home: HomeModel
    private let logger = Logger(subsystem: "com.softmanh.softdeck.ios", category: "control")
    private var attemptID: UUID?
    private var worker: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var requests: ControlRequests?
    private var didDisconnect = false
    private var foreground = false
    private var presenceID = UUID()
    private var verifiedAt: ContinuousClock.Instant?
    private(set) var phase = Phase.disconnected
    private(set) var failure: ControlFailure?
    private(set) var cache: [DeviceID: ControlRevision] = [:]
    private(set) var activeApplication: String?
    private(set) var latency: Duration?
    private(set) var lastConnected: Date?
    private(set) var metrics: ControlDiagnostics?
    private(set) var missedHeartbeat = false
    private(set) var retry = 0
    private(set) var selected: DeviceID?
    private(set) var name: String?
    var automaticConnection = false {
        didSet { dependencies.defaults.set(automaticConnection, forKey: "softdeck.control.automatic") }
    }

    var reconnect = false {
        didSet { dependencies.defaults.set(reconnect, forKey: "softdeck.control.reconnect") }
    }

    var enabled: Bool {
        dependencies.configuration.environment != .production
    }

    var busy: Bool {
        attemptID != nil || closeTask != nil
    }

    var connectionState: SessionState {
        home.sessionState
    }

    init(dependencies: AppDependencies, home: HomeModel) {
        self.dependencies = dependencies
        self.home = home
        automaticConnection = dependencies.defaults.bool(forKey: "softdeck.control.automatic")
        reconnect = dependencies.defaults.bool(forKey: "softdeck.control.reconnect")
        selected = dependencies.defaults.string(forKey: "softdeck.control.selection")
            .flatMap(UUID.init(uuidString:)).map(DeviceID.init)
    }

    func controlAddress(for id: DeviceID) -> (host: String, port: String)? {
        let key = "softdeck.control.address.\(id.rawValue)"
        guard let parts = dependencies.defaults.stringArray(forKey: key), parts.count == 2 else { return nil }
        return (parts[0], parts[1])
    }

    func saveControlAddress(host: String, port: String, for id: DeviceID) throws {
        _ = try ControlDiscovery.manualIPv4(host: host, port: port)
        dependencies.defaults.set([host, port], forKey: "softdeck.control.address.\(id.rawValue)")
    }

    func clearControlAddress(for id: DeviceID) {
        dependencies.defaults.removeObject(forKey: "softdeck.control.address.\(id.rawValue)")
    }

    func restoreSelection(from peers: [PairedDevice]) {
        guard let selected, let peer = peers.first(where: { $0.id == selected }),
              peer.status == .trusted else { return }
        name = peer.name
    }

    func switchTo(_ peer: PairedDevice) {
        guard selected != peer.id else { return }
        disconnect(graceful: false)
        connect(peer)
    }

    func connect(_ peer: PairedDevice) {
        guard enabled, !busy, peer.status == .trusted else { return }
        didDisconnect = false
        let id = UUID()
        attemptID = id
        if selected != peer.id {
            lastConnected = nil
        }
        selected = peer.id
        metrics = nil
        name = peer.name
        dependencies.defaults.set(peer.id.rawValue.uuidString, forKey: "softdeck.control.selection")
        worker = Task { [weak self] in await self?.run(peer, id: id) }
    }

    func executeAudio(_ action: ControlAudioAction) async throws {
        guard phase == .connected, let requests else { throw ControlFailure.sessionClosed }
        try await requests.executeAudio(action)
    }

    func requestResources() async throws -> [ResourceSummary] {
        guard phase == .connected, let requests, let agent = selected else { throw ControlFailure.sessionClosed }
        guard case let .resources(items) = try await requests.request(.resourceList),
              phase == .connected, selected == agent, items.allSatisfy({ $0.agentID == agent })
        else { throw ControlFailure.invalidMessage }
        return items
    }

    func openResource(_ resource: ResourceBinding) async throws {
        guard phase == .connected, let requests else { throw ControlFailure.sessionClosed }
        guard selected == resource.agentID else { throw ControlFailure.resourceNotFound }
        try await requests.openResource(resource)
    }

    func requestStudioDeck() async throws -> ControlStudioDeck {
        guard phase == .connected, let requests else { throw ControlFailure.sessionClosed }
        guard case let .studioDeck(snapshot) = try await requests.request(.studioDeck),
              self.requests === requests, phase == .connected
        else { throw ControlFailure.invalidMessage }
        return snapshot
    }

    func activate() async {
        foreground = true
        let token = UUID()
        presenceID = token
        guard enabled, automaticConnection, !busy, !didDisconnect, failure?.mayReconnect != false,
              let selected else { return }
        do {
            guard let peer = try await dependencies.pairingTrust.trustedPeer(selected),
                  !Task.isCancelled, foreground, presenceID == token, !didDisconnect,
                  automaticConnection else { return }
            connect(peer)
        } catch PairingError.revoked {
            if presenceID == token {
                trustChanged(selected)
            }
        } catch {
            return
        }
    }

    func background() {
        foreground = false
        presenceID = UUID()
        disconnect(graceful: false, userInitiated: false)
    }

    func disconnect(graceful: Bool = true, userInitiated: Bool = true) {
        if userInitiated {
            didDisconnect = true
        }
        let request = requests
        let task = worker
        clearSession()
        closeTask?.cancel()
        closeTask = nil
        if graceful, let request, let task {
            phase = .disconnecting
            home.setControlSession(.disconnecting)
            closeTask = Task { [weak self] in
                _ = try? await request.request(.disconnect, timeout: .seconds(2))
                task.cancel()
                if !Task.isCancelled {
                    self?.closeTask = nil
                    self?.phase = .disconnected
                    self?.home.setControlSession(.disconnected)
                }
            }
        } else {
            task?.cancel()
            phase = .disconnected
        }
    }

    func trustChanged(_ id: DeviceID) {
        cache[id] = nil
        if selected == id {
            disconnect(graceful: false)
            selected = nil
            name = nil
            dependencies.defaults.removeObject(forKey: "softdeck.control.selection")
            phase = .revoked
        }
    }

    private func run(_ peer: PairedDevice, id: UUID) async {
        defer {
            if attemptID == id {
                clearSession()
                if phase != .failed, phase != .revoked {
                    phase = .disconnected
                }
            }
        }
        failure = nil
        retry = 0
        while !Task.isCancelled, attemptID == id {
            do {
                try await connectOnce(peer, id: id)
                throw ControlFailure.sessionClosed
            } catch is CancellationError {
                return
            } catch {
                guard attemptID == id else { return }
                let reason = (error as? ControlFailure) ?? .deviceNotTrusted
                failure = reason
                latency = nil
                home.setControlSession(.disconnected)
                requests = nil
                logger.notice("Control session closed: \(reason.rawValue, privacy: .public)")
                if reason == .deviceRevoked {
                    phase = .revoked
                    cache[peer.id] = nil
                    return
                }
                if let wait = retryDelay(reason) {
                    phase = .reconnecting
                    home.setControlSession(.reconnecting)
                    retry += 1
                    do { try await Task.sleep(for: wait) } catch { return }
                } else {
                    phase = .failed
                    return
                }
            }
        }
    }

    private func retryDelay(_ reason: ControlFailure) -> Duration? {
        guard reconnect, reason.mayReconnect else { return nil }
        if let verifiedAt, verifiedAt.duration(to: .now) >= .seconds(60) {
            retry = 0
        }
        verifiedAt = nil
        return ControlBackoff().delay(attempt: retry, random: Double.random(in: 0 ... 1))
    }

    private func connectOnce(_ peer: PairedDevice, id: UUID) async throws {
        phase = .discovering
        home.setControlSession(.discovering)
        let local = try await dependencies.pairingIdentity.load(
            name: dependencies.defaults.string(forKey: "softdeck.pairing.name") ?? "SoftDeck Mobile",
            platform: .iOS, appVersion: dependencies.configuration.version.version, hasExistingTrust: true
        )
        let endpoint: NWEndpoint
        if let address = controlAddress(for: peer.id) {
            endpoint = try ControlDiscovery.manualIPv4(host: address.host, port: address.port)
        } else {
            endpoint = try await ControlDiscovery.resolve(peer.id)
        }
        try Task.checkCancellation()
        guard attemptID == id else { throw CancellationError() }
        phase = .connecting
        home.setControlSession(.connecting)
        let trust = dependencies.pairingTrust
        try await ControlClient().run(
            endpoint: endpoint, expected: peer, local: local, trust: trust
        ) { [weak self] event in
            await self?.apply(event, attempt: id, device: peer.id)
        }
    }

    private func clearSession() {
        activeApplication = nil
        attemptID = nil
        worker = nil
        requests = nil
        latency = nil
        verifiedAt = nil
        missedHeartbeat = false
        home.setControlSession(.disconnected)
    }
}

extension MobileControlModel {
    private func apply(_ event: ControlClientUpdate, attempt: UUID, device: DeviceID) async {
        guard attemptID == attempt else { return }
        switch event {
        case .authenticating:
            phase = .authenticating
            home.setControlSession(.authenticating)
        case .synchronizing: phase = .synchronizing
        case let .connected(session, initial, requests):
            phase = .connected
            failure = nil
            missedHeartbeat = false
            lastConnected = Date()
            verifiedAt = .now
            self.requests = requests
            activeApplication = initial.snapshot.activeApplication
            cache[device] = initial.withoutApplicationContext
            home.setControlSession(.connected(session))
            let current = await requests.diagnostics()
            guard attemptID == attempt else { return }
            metrics = current
        case let .revision(update):
            activeApplication = update.snapshot.activeApplication
            cache[device] = update.withoutApplicationContext
        case let .heartbeat(value):
            let current = await requests?.diagnostics()
            guard attemptID == attempt else { return }
            latency = value
            metrics = current
            missedHeartbeat = value == nil
        }
    }

    func installedApplications() async throws -> [ControlApplication] {
        guard phase == .connected, let requests else { throw ControlFailure.sessionClosed }
        let token = attemptID
        var apps: [ControlApplication] = []
        var offset = 0
        while apps.count < ControlLimits.inventory {
            guard case let .applications(page, next) = try await requests.request(.applications, offset: offset),
                  attemptID == token else { throw ControlFailure.invalidMessage }
            apps.append(contentsOf: page)
            guard let next, next > offset else { break }
            offset = next
        }
        return apps
    }
}

struct MobileControlPanel: View {
    let control: MobileControlModel

    var body: some View {
        Section(localized("Control Connection")) {
            let label = localized(control.phase.rawValue)
            SDConnectionIndicator(state: control.connectionState, announces: true, label: label)
                .accessibilityIdentifier("control-status")
            if control.phase == .connected {
                let health = control.missedHeartbeat ? "Heartbeat delayed" :
                    (control.latency == nil ? "Checking connection health" : "Connection verified")
                Text(localized(health))
            }
            if let name = control.name {
                LabeledContent(localized("Selected Agent"), value: name)
            }
            if control.retry > 0 {
                LabeledContent(localized("Reconnect attempt"), value: control.retry.formatted())
            }
            if let latency = control.latency, control.phase == .connected {
                let timing = latency.formatted(.units(allowed: [.milliseconds]))
                LabeledContent(localized("Measured latency"), value: timing)
            }
            if let last = control.lastConnected {
                LabeledContent(localized("Last successful connection"), value: last.formatted())
            }
            if let id = control.selected, let cached = control.cache[id] {
                LabeledContent(localized("Agent status"), value: localized(cached.snapshot.lifecycle))
                LabeledContent(localized("Capabilities"), value: cached.snapshot.capabilities.count.formatted())
                if control.phase != .connected {
                    Text(localized("Cached information is stale"))
                }
            }
            if let failure = control.failure {
                Text(localized("control.error.\(failure.rawValue)"))
            }
            if control.enabled {
                MobileControlPreferences(control: control)
                if control.busy {
                    Button(localized("Disconnect")) { control.disconnect() }
                        .accessibilityIdentifier("control-disconnect")
                }
            } else {
                Text(localized("Control communication is unavailable in Production"))
            }
            ShareLink(item: diagnostics) {
                Label(localized("Share network diagnostics"), systemImage: "square.and.arrow.up")
            }
        }
    }

    private var diagnostics: String {
        let failure = control.failure?.rawValue ?? "none"
        let phase = control.phase.rawValue
        var rows = [
            "SoftDeck control v1", "State: \(phase)", "Reconnect attempts: \(control.retry)", "Error: \(failure)",
        ]
        if let metrics = control.metrics {
            rows += [
                "Pending requests: \(metrics.pendingRequests)", "Writes in flight: \(metrics.writesInFlight)",
                "Application requests sent: \(metrics.messagesSent)",
                "Application responses and events received: \(metrics.messagesReceived)",
            ]
        }
        if let latency = control.latency {
            rows.append("RTT: \(latency.formatted(.units(allowed: [.milliseconds])))")
        }
        return rows.joined(separator: "\n")
    }
}

struct MobileControlPreferences: View {
    @Bindable var control: MobileControlModel

    var body: some View {
        Toggle(localized("Connect on app launch"), isOn: $control.automaticConnection)
        Toggle(localized("Reconnect automatically"), isOn: $control.reconnect)
    }
}
