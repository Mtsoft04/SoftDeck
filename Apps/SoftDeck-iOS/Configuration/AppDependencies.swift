import Foundation
import SoftDeckActions
import SoftDeckCore
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SoftDeckStorage

@MainActor
struct AppDependencies {
    let configuration: AppConfiguration
    let logger: AppLogger
    let repositories: ApplicationRepositories
    let services: ApplicationServices
    let events: EventBus
    let connection: ConnectionCoordinator
    let actionRegistry: ActionRegistry
    let authentication: any SessionAuthenticating
    let credentials: any SecureStorage
    let isolatedUITest: Bool
    let defaults: UserDefaults
    let pairingIdentity: PairingIdentityStore
    let pairingTrust: PairingTrustStore

    init(
        configuration: AppConfiguration, logger: AppLogger, repositories: ApplicationRepositories,
        clock: ApplicationClock, identifiers: IdentifierGenerator, connector: any SessionConnecting,
        authentication: any SessionAuthenticating, credentials: any SecureStorage, isolatedUITest: Bool = false,
        defaults: UserDefaults = .standard
    ) {
        let events = EventBus(clock: clock, identifiers: identifiers)
        let context = MutationContext(clock: clock, identifiers: identifiers, events: events)
        self.configuration = configuration
        self.logger = logger
        self.repositories = repositories
        services = ApplicationServices(repositories: repositories, context: context)
        self.events = events
        connection = ConnectionCoordinator(connector: connector, events: events)
        actionRegistry = ActionRegistry(context: context)
        self.authentication = authentication
        self.credentials = credentials
        self.isolatedUITest = isolatedUITest
        self.defaults = defaults
        let namespace = "com.softmanh.softdeck.ios.pairing"
        pairingIdentity = PairingIdentityStore(storage: credentials, namespace: namespace)
        pairingTrust = PairingTrustStore(storage: credentials, namespace: namespace)
    }

    static func local(library: SwiftDataLibrary, isolatedUITest: Bool = false) -> Self {
        let offline = InMemoryRepositories()
        let repositories = ApplicationRepositories(
            profiles: library, decks: library, buttons: library, devices: offline, settings: library, macros: library
        )
        let bundle = Bundle.main
        let configuration = AppConfiguration(
            infoDictionary: bundle.infoDictionary ?? [:],
            fallbackDisplayName: "SoftDeck"
        )
        let defaults: UserDefaults
        if isolatedUITest {
            let token = ProcessInfo.processInfo.environment["SOFTDECK_UI_TEST_STORE"].flatMap(UUID.init(uuidString:))
                ?? UUID()
            guard let suite = UserDefaults(suiteName: "softdeck.ios.ui.\(token.uuidString)") else {
                preconditionFailure("Could not create the isolated UI test preference suite.")
            }
            defaults = suite
        } else {
            defaults = .standard
        }
        return Self(
            configuration: configuration,
            logger: AppLogger(
                subsystem: bundle.bundleIdentifier ?? "com.softmanh.softdeck.ios",
                minimumLevel: configuration.logLevel
            ),
            repositories: repositories, clock: .system, identifiers: .random,
            connector: OfflineSessionConnector(), authentication: DenySessionAuthentication(),
            credentials: isolatedUITest ? UITestSecureStorage() : KeychainSecureStorage(),
            isolatedUITest: isolatedUITest, defaults: defaults
        )
    }

    func makeHomeModel() -> HomeModel {
        HomeModel(configuration: configuration, connection: connection)
    }
}

private actor UITestSecureStorage: SecureStorage {
    private var values: [SecureStorageKey: Data] = [:]

    func read(_ key: SecureStorageKey) -> Data? {
        values[key]
    }

    func write(_ data: Data, for key: SecureStorageKey) {
        values[key] = data
    }

    func remove(_ key: SecureStorageKey) {
        values.removeValue(forKey: key)
    }
}
