import Foundation
import SoftDeckActions
import SoftDeckCore
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckSecurity
import SoftDeckStorage

@MainActor
struct AgentDependencies {
    let configuration: AppConfiguration
    let clock: ApplicationClock
    let identifiers: IdentifierGenerator
    let store: AgentPreferenceStore
    let theme: SDThemeManager
    let registry: ApplicationRegistryService
    let permissions: any AgentPermissionChecking
    let login: any LaunchAtLoginService
    let devices: any SoftDeckModels.DeviceRepository
    let trust: any DeviceTrustStore
    let connections: any AgentConnectionService
    let actions: any AgentActionExecutionService
    let log: AgentLog

    static func live() -> Self {
        let bundle = Bundle.main
        let configuration = AppConfiguration(infoDictionary: bundle.infoDictionary ?? [:],
                                             fallbackDisplayName: "SoftDeck Agent")
        let clock = ApplicationClock.system
        let identifiers = IdentifierGenerator.random
        let events = EventBus(clock: clock, identifiers: identifiers)
        let context = MutationContext(clock: clock, identifiers: identifiers, events: events)
        let registry = ActionRegistry(context: context, authorization: DenyActionAuthorization())
        let roots = [
            URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/System/Applications"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
        ]
        let defaults = localDefaults()
        return Self(
            configuration: configuration, clock: clock, identifiers: identifiers,
            store: AgentPreferenceStore(defaults: defaults),
            theme: SDThemeManager(store: SDDefaultsThemeStore(defaults: defaults)),
            registry: ApplicationRegistryService(scanner: ApplicationScanner(roots: roots),
                                                 monitor: WorkspaceApplicationMonitor()),
            permissions: MacPermissionService(), login: MacLaunchAtLoginService(), devices: InMemoryRepositories(),
            trust: UnpairedAgentDevices(), connections: UnavailableAgentConnection(),
            actions: UnavailableAgentActions(registry: registry),
            log: AgentLog(subsystem: bundle.bundleIdentifier ?? "com.softmanh.softdeck.agent",
                          level: configuration.logLevel, retainsEntries: configuration.features.diagnosticsEnabled,
                          clock: clock)
        )
    }

    private static func localDefaults() -> UserDefaults {
        if let token = uiTestToken, let defaults = UserDefaults(suiteName: "softdeck.agent.ui.\(token.uuidString)") {
            return defaults
        }
        return .standard
    }

    nonisolated static var uiTestToken: UUID? {
        #if DEBUG
            ProcessInfo.processInfo.environment["SOFTDECK_AGENT_UI_TEST_STORE"].flatMap(UUID.init(uuidString:))
        #else
            nil
        #endif
    }
}

struct UnpairedAgentDevices: DeviceTrustStore {
    func trust(for _: DeviceID) async throws -> DeviceTrust {
        .unknown
    }
}
