import AppKit
import Foundation
import ServiceManagement
import SoftDeckActions
@testable import SoftDeckAgent
import SoftDeckCore
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SoftDeckStorage
import Testing

@MainActor
private final class RecordingService: AgentService {
    let health = AgentServiceHealth.healthy
    let record: (String) -> Void
    let fails: Bool

    init(fails: Bool = false, record: @escaping (String) -> Void) {
        self.record = record
        self.fails = fails
    }

    func initialize() async throws {
        record("initialize")
    }

    func start() async throws {
        record("start")
        if fails {
            throw AgentPreferenceError.invalid
        }
    }

    func stop() {
        record("stop")
    }
}

@MainActor
@Test func lifecycleOrdersStartupAndStopsInReverse() async {
    var events: [String] = []
    let first = RecordingService { events.append("first-\($0)") }
    let second = RecordingService { events.append("second-\($0)") }
    let lifecycle = AgentLifecycle(services: [
        .init(service: first, required: true), .init(service: second, required: false),
    ])
    await lifecycle.start()
    await lifecycle.start()
    #expect(lifecycle.state == .running)
    lifecycle.stop()
    lifecycle.stop()
    #expect(lifecycle.state == .stopped)
    let expected = [
        "first-initialize", "first-start", "second-initialize", "second-start", "second-stop", "first-stop",
    ]
    #expect(events == expected)
    await lifecycle.restart()
    #expect(lifecycle.state == .running)
    lifecycle.shutdown()
    #expect(lifecycle.state == .stopped)
}

@MainActor
@Test func startupCleansPartialFailureAndDistinguishesOptionalServices() async {
    for required in [true, false] {
        var events: [String] = []
        let first = RecordingService { events.append("first-\($0)") }
        let broken = RecordingService(fails: true) { events.append("broken-\($0)") }
        let lifecycle = AgentLifecycle(services: [
            .init(service: first, required: true), .init(service: broken, required: required),
        ])
        await lifecycle.start()
        #expect(lifecycle.state == (required ? .failed : .degraded))
        #expect(events.contains("broken-stop"))
        #expect(events.contains("first-stop") == required)
        lifecycle.shutdown()
        #expect(events.last == "first-stop")
    }
}

@MainActor
private final class WaitingService: AgentService {
    var health = AgentServiceHealth.healthy
    var ready: CheckedContinuation<Void, Never>?
    var stopped = 0

    func initialize() async throws {}
    func start() async throws {
        await withCheckedContinuation { ready = $0 }
    }

    func stop() {
        stopped += 1
    }
}

@MainActor
@Test func lifecycleRejectsOverlapAndRecoversFromCancellation() async {
    let service = WaitingService()
    let lifecycle = AgentLifecycle(services: [.init(service: service, required: true)])
    let task = Task { await lifecycle.start() }
    while service.ready == nil {
        await Task.yield()
    }
    #expect(lifecycle.state == .starting)
    await lifecycle.restart()
    lifecycle.stop()
    #expect(lifecycle.state == .starting)
    task.cancel()
    service.ready?.resume()
    service.ready = nil
    await task.value
    #expect(lifecycle.state == .stopped)
    #expect(service.stopped == 1)
}

@MainActor
private final class TestMonitor: RunningApplicationService {
    var update: (@MainActor (Set<URL>) -> Void)?
    func start(_ changed: @escaping @MainActor (Set<URL>) -> Void) {
        update = changed
    }

    func stop() {
        update = nil
    }
}

@MainActor
private final class TestPermissions: AgentPermissionChecking {
    var result = AgentPermissionStatus.unknown
    var requests = 0
    func check(_ permission: AgentPermission) -> AgentPermissionStatus {
        permission == .automation ? .unavailable : result
    }

    func request(_: AgentPermission) {
        requests += 1
    }
}

@MainActor
private final class TestLogin: LaunchAtLoginService {
    var status = LoginRegistration.disabled
    func setEnabled(_ enabled: Bool) async throws {
        status = enabled ? .approvalRequired : .disabled
    }
}

@MainActor
private struct AgentFixture {
    let defaults: UserDefaults
    let suite: String
    let permissions = TestPermissions()
    let monitor = TestMonitor()
    let login = TestLogin()

    init() throws {
        suite = "softdeck.agent.tests.\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    func model(roots: [URL] = []) -> AgentState {
        let clock = ApplicationClock(now: { Date(timeIntervalSince1970: 10) })
        let ids = IdentifierGenerator(generate: {
            UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 5))
        })
        let log = AgentLog(subsystem: "SoftDeckTests", level: .debug, retainsEntries: true, capacity: 2, clock: clock)
        let context = MutationContext(clock: clock, identifiers: ids, events: EventBus(clock: clock, identifiers: ids))
        let info = ["SoftDeckDiagnosticsEnabled": "YES", "SoftDeckLogLevel": "debug"]
        let dependencies = AgentDependencies(
            configuration: AppConfiguration(infoDictionary: info, fallbackDisplayName: "Fixture Agent"),
            clock: clock, identifiers: ids, store: AgentPreferenceStore(defaults: defaults),
            theme: SDThemeManager(), registry: ApplicationRegistryService(
                scanner: ApplicationScanner(roots: roots), monitor: monitor
            ),
            permissions: permissions, login: login, devices: InMemoryRepositories(), trust: UnpairedAgentDevices(),
            connections: UnavailableAgentConnection(),
            actions: UnavailableAgentActions(registry: ActionRegistry(context: context)),
            log: log
        )
        return AgentState(dependencies: dependencies, isolatedStorage: true, applyDockPolicy: { _ in true })
    }

    func cleanUp() {
        defaults.removePersistentDomain(forName: suite)
    }
}

@MainActor
@Test func bootstrapPersistsIdentityAndPreferencesAndNeverPrompts() async throws {
    let fixture = try AgentFixture()
    defer { fixture.cleanUp() }
    let model = fixture.model()
    await model.bootstrap()
    #expect(!model.studio.allowsDailyBackups)
    await #expect(throws: PairingError.trustPersistenceFailed) { try await model.pairing.trust.list() }
    await model.bootstrap()
    #expect(model.status == .running)
    #expect(model.connectedDeviceCount == 0)
    #expect(model.knownDevices.isEmpty)
    #expect(fixture.permissions.requests == 0)
    #expect(model.capability(.discovery) == .available)
    #expect(model.capability(.keyboard) == .permissionRequired)
    fixture.permissions.result = .granted
    model.refreshPermissions()
    #expect(model.capability(.keyboard) == .planned)
    #expect(model.availableCapabilities == 1)
    await model.changeLogin(true)
    #expect(model.loginStatus == .approvalRequired)
    var prefs = try #require(model.localState?.preferences)
    prefs.displayName = "   "
    #expect(!model.updateSettings(prefs))
    prefs.displayName = " Studio Mac "
    prefs.appearance = .light
    #expect(model.updateSettings(prefs))
    let reopened = fixture.model()
    await reopened.bootstrap()
    #expect(reopened.localState?.identity == model.localState?.identity)
    #expect(reopened.localState?.preferences.displayName == "Studio Mac")
    #expect(reopened.dependencies.theme.mode == .light)
}

@MainActor
@Test func bootstrapKeepsInvalidStorageAndRetriesAfterCorrection() async throws {
    let fixture = try AgentFixture()
    defer { fixture.cleanUp() }
    let key = "softdeck.agent.local-state"
    let bad = Data("not an archive".utf8)
    fixture.defaults.set(bad, forKey: key)
    let model = fixture.model()
    await model.bootstrap()
    #expect(model.bootstrapper.phase == .failed)
    #expect(fixture.defaults.data(forKey: key) == bad)
    fixture.defaults.removeObject(forKey: key)
    await model.bootstrap()
    #expect(model.bootstrapper.phase == .ready)
}

@MainActor
@Test func applicationRegistryReadsFixturesAndTracksRunningURLs() async throws {
    let fixture = try AgentFixture()
    defer { fixture.cleanUp() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    for name in ["A Editor", "B Editor"] {
        let contents = root.appendingPathComponent("\(name).app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = [
            "CFBundleIdentifier": "test.softdeck.editor", "CFBundlePackageType": "APPL",
            "CFBundleName": name, "CFBundleShortVersionString": "1",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }
    let model = fixture.model(roots: [root.resolvingSymlinksInPath()])
    await model.bootstrap()
    let catalog = model.registry.catalog
    #expect(catalog.search("editor").map(\.name) == ["A Editor", "B Editor"])
    #expect(catalog.search("No matching application").isEmpty)
    let first = try #require(catalog.lookup(bundleIdentifier: "test.softdeck.editor"))
    #expect(first.name == "A Editor")
    #expect(first.version == "1")
    fixture.monitor.update?([first.url])
    #expect(model.registry.running == [first.url])
    model.stop()
    #expect(model.registry.running.isEmpty)
    #expect(fixture.monitor.update == nil)
}

@MainActor
@Test func denialAndDiagnosticOutputStayFailClosed() async throws {
    let fixture = try AgentFixture()
    defer { fixture.cleanUp() }
    let model = fixture.model()
    await model.bootstrap()
    let type = try #require(ActionTypeID(rawValue: "softdeck.testing.echo"))
    let request = try ActionExecutionRequest(id: RequestID(), typeID: type, schemaVersion: 1,
                                             configuration: ActionConfiguration())
    await #expect(throws: AuthorizationFailure.unauthenticated) {
        try await model.dependencies.actions.execute(request, context: .init(session: nil, executionPlatform: .macOS))
    }
    let session = AuthenticatedSession(id: SessionID(), deviceID: DeviceID())
    let context = ActionExecutionContext(session: session, executionPlatform: .macOS)
    await #expect(throws: AuthorizationFailure.denied) {
        try await model.dependencies.actions.execute(request, context: context)
    }
    await #expect(throws: ConnectionFailure.unavailable) { try await model.dependencies.connections.startListening() }
    let report = AgentDiagnosticsService.report(model.diagnostics, version: "1.0", systemVersion: "14.0")
    #expect(report.contains("Connection service: Unavailable"))
    #expect(!report.contains("Fixture Agent"))
    #expect(!report.contains("/Applications"))
    let malformed = AgentDiagnosticsService.report(
        [], version: "/Users/private", systemVersion: "unknown: secret",
        build: "synthetic-build-canary", architecture: "synthetic-host-canary", activeSessions: 2, securityEvents: 1
    )
    #expect(!malformed.contains("private"))
    #expect(!malformed.contains("secret"))
    #expect(!malformed.contains("canary"))
    #expect(malformed.contains("Active sessions: 2"))
    #expect(malformed.contains("Retained security events: 1"))
    #expect(model.log.entries.count == 2)
    #expect(model.log.entries.allSatisfy { !$0.message.contains("/") })
    model.log.clear()
    #expect(model.log.entries.isEmpty)
}

@Test func mapsPublicPermissionAndLoginStatuses() {
    #expect(MacPermissionService.status(false) == .unknown)
    #expect(MacPermissionService.status(true) == .granted)
    #expect(LoginRegistration(.enabled) == .enabled)
    #expect(LoginRegistration(.notRegistered) == .disabled)
    #expect(LoginRegistration(.requiresApproval) == .approvalRequired)
    #expect(LoginRegistration(.notFound) == .unavailable)
}

@MainActor
@Test func localExecutorsRejectInvalidAudioAndApplicationTargetsBeforeChangingSystemState() async throws {
    #expect(throws: LocalActionFailure.rejected) {
        try LocalAudioExecutor().execute(.set, percentage: 101)
    }
    let root = FileManager.default.temporaryDirectory
    let target = DesktopApplication(url: root, bundleIdentifier: "com.softdeck.invalid", name: "Fixture",
                                    version: nil, category: nil, architectures: [])
    await #expect(throws: LocalActionFailure.unavailable) {
        try await WorkspaceApplicationExecutor().execute(.launch, application: target)
    }
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["SOFTDECK_TEST_NATIVE_LAUNCH"] == "1"))
func nativeActionLaunchesTheInstalledCalculator() async throws {
    let bundleID = "com.apple.calculator"
    let installed = try #require(NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID))
    let target = installed.resolvingSymlinksInPath().standardizedFileURL
    let app = DesktopApplication(url: target, bundleIdentifier: bundleID, name: "Calculator",
                                 version: nil, category: nil, architectures: [])
    try await WorkspaceApplicationExecutor().execute(.launch, application: app)
    #expect(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains { !$0.isTerminated })
}

@MainActor
@Test func resourcesRequireApprovalAndKeepIdentityWhenRelinked() async throws {
    let namespace = "com.softmanh.softdeck.tests.resources." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: namespace))
    defer { defaults.removePersistentDomain(forName: namespace) }
    let dir = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let initial = dir.appending(path: "initial.txt")
    let replacement = dir.appending(path: "replacement.txt")
    try Data("initial".utf8).write(to: initial)
    try Data("replacement".utf8).write(to: replacement)
    var opened: [URL] = []
    let repository = DesktopResources(defaults: defaults) { _, url, _ in opened.append(url) }
    let agent = DeviceID()
    let item = try #require(try repository.register([initial, initial], owner: agent).first)
    #expect(repository.entries.count == 1)
    let binding = ResourceBinding(agentID: agent, resourceID: item.id, mode: .open)
    await #expect(throws: ControlFailure.resourceApprovalRequired) { try await repository.run(binding) }
    #expect(opened.isEmpty)
    try repository.update(item, name: item.name, shared: true)
    #expect(repository.summaries(owner: agent).map(\.id) == [item.id])
    try await repository.run(binding)
    #expect(opened == [initial])
    try FileManager.default.removeItem(at: initial)
    await #expect(throws: ControlFailure.resourceNotFound) { try await repository.run(binding) }
    try repository.relink(item, to: replacement)
    let reopened = DesktopResources(defaults: defaults)
    #expect(reopened.entries.first?.id == item.id)
    #expect(reopened.summaries(owner: agent).isEmpty)
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["SOFTDECK_TEST_NATIVE_RESOURCE"] == "1"))
func nativeResourceOpenUsesWorkspace() async throws {
    let namespace = "com.softmanh.softdeck.tests.native-resource." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: namespace))
    defer { defaults.removePersistentDomain(forName: namespace) }
    let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let resource = folder.appending(path: "SoftDeck Phase 18.11.txt")
    try Data("SoftDeck native resource smoke test".utf8).write(to: resource)
    let repository = DesktopResources(defaults: defaults)
    let agent = DeviceID()
    let entry = try #require(try repository.register([resource], owner: agent).first)
    try repository.update(entry, name: entry.name, shared: true)
    try await repository.run(ResourceBinding(agentID: agent, resourceID: entry.id, mode: .open))
}
