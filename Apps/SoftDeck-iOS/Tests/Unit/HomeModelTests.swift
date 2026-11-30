import Foundation
import Network
@testable import SoftDeck
import SoftDeckCloud
import SoftDeckCore
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SoftDeckStorage
import Testing

@MainActor
private struct ApplicationFixture {
    let dependencies: AppDependencies
    let date = Date(timeIntervalSince1970: 100)
    let uuid: UUID

    init() throws {
        uuid = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000123"))
        let uuid = uuid
        let date = date
        let configuration = AppConfiguration(
            infoDictionary: ["SoftDeckEnvironment": "staging"], fallbackDisplayName: "SoftDeck"
        )
        let store = InMemoryRepositories()
        let repositories = ApplicationRepositories(
            profiles: store, decks: store, buttons: store, devices: store, settings: store, macros: store
        )
        dependencies = AppDependencies(
            configuration: configuration, logger: AppLogger(subsystem: "SoftDeckTests", minimumLevel: .error),
            repositories: repositories, clock: ApplicationClock(now: { date }),
            identifiers: IdentifierGenerator(generate: { uuid }), connector: OfflineSessionConnector(),
            authentication: DenySessionAuthentication(), credentials: UnavailableSecureStorage()
        )
    }
}

@MainActor
@Test func homeStartsAndRemainsDisconnectedWithOfflineProvider() async throws {
    let dependencies = try ApplicationFixture().dependencies
    let model = dependencies.makeHomeModel()

    #expect(model.connectionStatus == .disconnected)
    await model.refreshConnectionStatus()
    #expect(model.connectionStatus == .disconnected)
    #expect(model.configuration.environment.rawValue == "staging")

    let settings = ApplicationSettingsModel(useCases: dependencies.services.settings, logger: dependencies.logger)
    await settings.load()
    #expect(settings.value == ApplicationSettings())
    #expect(settings.problem == nil)
}

@MainActor
@Test func composedUseCasesPreserveIdsOwnershipAndPublishOnlyAfterSuccess() async throws {
    let fixture = try ApplicationFixture()
    let services = fixture.dependencies.services
    let subscription = await fixture.dependencies.events.subscribe()
    defer { subscription.cancel() }
    var events = subscription.stream.makeAsyncIterator()

    let profile = try await services.profiles.createProfile(ProfileInput(name: " Main "))
    #expect(profile.id == ProfileID(fixture.uuid))
    #expect(profile.createdAt == fixture.date)
    #expect(profile.name == "Main")
    #expect(await events.next()?.event == .profileCreated(profile.id))
    let updated = try await services.profiles.updateProfile(id: profile.id, input: ProfileInput(name: "Renamed"))
    #expect(try await services.profiles.listProfiles() == [updated])
    #expect(await events.next()?.event == .profileUpdated(profile.id))

    let input = try DeckInput(name: "Deck", layout: GridLayout(rows: 2, columns: 2))
    let deck = try await services.decks.createDeck(profileID: profile.id, input: input)
    #expect(deck.profileID == profile.id)
    #expect(await events.next()?.event == .deckCreated(deck.id))
    await #expect(throws: RepositoryFailure.ownedRecordsExist) {
        try await services.profiles.deleteProfile(id: profile.id)
    }
    #expect(try await services.decks.listDecks(profileID: profile.id) == [deck])
    let resized = try DeckInput(name: "Large", layout: GridLayout(rows: 3, columns: 3))
    #expect(try await services.decks.updateDeck(id: deck.id, input: resized).layout == resized.layout)
    #expect(await events.next()?.event == .deckUpdated(deck.id))

    let first = try GridPosition(row: 0, column: 0)
    let second = try GridPosition(row: 2, column: 2)
    let appearance = try ButtonAppearance()
    let button = try await services.buttons.addDeckButton(
        deckID: deck.id, input: DeckButtonInput(title: "Button", position: first, appearance: appearance)
    )
    #expect(await events.next()?.event == .buttonUpdated(button.id))
    let update = DeckButtonInput(title: "Renamed", position: first, appearance: appearance)
    #expect(try await services.buttons.updateDeckButton(id: button.id, input: update).title == "Renamed")
    #expect(await events.next()?.event == .buttonUpdated(button.id))
    #expect(try await services.buttons.moveDeckButton(id: button.id, to: second).position == second)
    #expect(await events.next()?.event == .buttonUpdated(button.id))
    try await services.buttons.removeDeckButton(id: button.id)
    #expect(await events.next()?.event == .buttonRemoved(button.id))
    try await services.decks.deleteDeck(id: deck.id)
    #expect(await events.next()?.event == .deckDeleted(deck.id))
    try await services.profiles.deleteProfile(id: profile.id)
    #expect(await events.next()?.event == .profileDeleted(profile.id))
    #expect(try await services.profiles.listProfiles().isEmpty)

    #expect(try await services.devices.listKnownDevices().isEmpty)
    let settings = ApplicationSettings(hapticsEnabled: false)
    try await services.settings.updateApplicationSettings(settings)
    #expect(try await services.settings.getApplicationSettings() == settings)
    #expect(await events.next()?.event == .settingsChanged(settings))
}

@MainActor
@Test func navigationAndSelectionMaintainWindowLocalState() async throws {
    let fixture = try ApplicationFixture()
    let services = fixture.dependencies.services
    let profile = try await services.profiles.createProfile(ProfileInput(name: "Profile"))
    let deck = try await services.decks.createDeck(
        profileID: profile.id, input: DeckInput(name: "Deck", layout: GridLayout(rows: 1, columns: 1))
    )
    let selection = ControlSelection(events: fixture.dependencies.events)
    await #expect(throws: RepositoryFailure.invalidOwner) { try await selection.select(deck: deck) }
    await selection.select(profile: profile)
    try await selection.select(deck: deck)
    #expect(selection.activeDeckID == deck.id)
    await selection.select(profile: nil)
    #expect(selection.activeDeckID == nil)

    let navigation = AppNavigation()
    navigation.present(.onboarding)
    navigation.show([.dashboard, .profiles, .profileDetail(profile.id), .deck(deck.id)])
    #expect(navigation.binding(for: .deck).wrappedValue == [.profiles, .profileDetail(profile.id), .deck(deck.id)])
    #expect(navigation.modal == nil)
    let lifecycle = AppLifecycleModel()
    lifecycle.update(.active)
    #expect(lifecycle.phase == .active)
}

private actor BootAttempt {
    private(set) var attempts = 0
    func open() async throws -> SwiftDataLibrary {
        attempts += 1
        guard attempts > 1 else { throw LocalLibraryError.unavailable }
        return try await SwiftDataLibrary.open(inMemory: true)
    }
}

@MainActor
@Test func bootstrapReportsFailureAndRetriesOnlyUntilReady() async {
    let fixture = BootAttempt()
    let boot = AppBootstrapper(isolatedUITest: true, open: fixture.open)
    await boot.start(appearance: .dark)
    guard case .failed = boot.state else {
        Issue.record("Expected a recoverable failure")
        return
    }
    await boot.start(appearance: .light)
    await boot.start(appearance: .oled)
    guard case let .ready(model) = boot.state else {
        Issue.record("Expected a loaded local library")
        return
    }
    #expect(await fixture.attempts == 2)
    #expect(model.profiles.count == 3)
    #expect(model.selection?.buttons.count == 12)
    #expect(model.settings.appearance == .light)
    #expect(!model.settings.onboardingCompleted)
}

@MainActor
@Test func applicationRecoversActiveProfileAndStoresOnboarding() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let boot = AppBootstrapper(isolatedUITest: true) { store }
    await boot.start(appearance: .dark)
    guard case let .ready(model) = boot.state else {
        Issue.record("Expected local bootstrap to succeed")
        return
    }
    let original = try #require(model.settings.activeProfileID)
    let next = try #require(model.profiles.first { $0.id != original })
    await model.select(profile: next.id)
    #expect(model.selection?.deck.profileID == next.id)
    #expect(await model.changeSettings { $0.onboardingCompleted = true })
    let restored = AppBootstrapper(isolatedUITest: true) { store }
    await restored.start(appearance: .oled)
    guard case let .ready(reopened) = restored.state else {
        Issue.record("Expected restored local session")
        return
    }
    #expect(reopened.settings.activeProfileID == next.id)
    #expect(reopened.settings.onboardingCompleted)
    await reopened.deleteProfile(id: next.id)
    #expect(reopened.settings.activeProfileID == original)
}

@MainActor
@Test func deckDraftDoesNotChangeDataUntilSaveAndOfflineActivationFailsClosed() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let boot = AppBootstrapper(isolatedUITest: true) { store }
    await boot.start(appearance: .dark)
    guard case let .ready(model) = boot.state else {
        Issue.record("Expected local bootstrap to succeed")
        return
    }
    let display = try #require(model.selection)
    let tiles = try await store.buttons(deckID: display.deck.id)
    let button = try #require(tiles.first)
    var draft = TileDraft(deckID: display.deck.id, position: button.position, button: button)
    draft.title = "   "
    #expect(throws: DomainError.invalidName) { try draft.input() }
    draft.title = "Local edit"
    #expect(try await store.button(id: button.id)?.title == button.title)
    await model.tapTile(button)
    #expect(model.notice == .disconnected)
    #expect(model.tileState == .error)
    #expect(await model.saveTile(draft))
    #expect(try await store.button(id: button.id)?.title == "Local edit")
    #expect(model.notice == .saved)
}

@MainActor
@Test func isolatedApplicationCanRestoreEncryptedBackupWithoutSharingKeys() async throws {
    let source = try await SwiftDataLibrary.open(inMemory: true)
    let boot = AppBootstrapper(isolatedUITest: true) { source }
    await boot.start(appearance: .dark)
    guard case let .ready(model) = boot.state else {
        Issue.record("Expected isolated application to load")
        return
    }

    let workspace = UUID()
    let key = CloudKey.generate()
    let vault = CloudKeyVault(store: model.dependencies.credentials)
    try await vault.save(key, workspace: workspace)
    let savedKey = try #require(try await vault.load(workspace: workspace))
    let bytes = try await CloudBackup.create(library: source, key: savedKey, workspace: workspace)
    let preview = try CloudBackup.preview(bytes, key: savedKey)

    let destination = try await SwiftDataLibrary.open(inMemory: true)
    let other = AppDependencies.local(library: destination, isolatedUITest: true)
    let otherVault = CloudKeyVault(store: other.credentials)
    #expect(try await otherVault.load(workspace: workspace) == nil)
    #expect(throws: CloudFailure.self) { try CloudBackup.preview(bytes, key: CloudKey.generate()) }

    let copied = try await destination.restorePortableWorkspace(preview)
    let restored = try await destination.profiles()
    #expect(copied == model.profiles.count)
    #expect(Set(restored.map(\.name)) == Set(model.profiles.map(\.profile.name)))
    #expect(Set(restored.map(\.id)).isDisjoint(with: model.profiles.map(\.id)))
}

@MainActor
@Test func independentNavigationStacksDoNotAllowConflictingPresentations() {
    let navigation = AppNavigation()
    let id = ProfileID()
    navigation.binding(for: .profiles).wrappedValue = [.profileDetail(id), .profileDetail(id)]
    #expect(navigation.binding(for: .profiles).wrappedValue == [.profileDetail(id)])
    #expect(navigation.binding(for: .devices).wrappedValue.isEmpty)
    navigation.present(.fullscreen)
    navigation.present(.onboarding)
    #expect(navigation.modal?.id == "fullscreen")
}

@MainActor
private final class TestIdleTimerApplication: IdleTimerApplication {
    var isIdleTimerDisabled = false
}

@MainActor
@Test func screenAwakeOwnersRestorePreviousTimerWhenInactiveOrDismissed() {
    let application = TestIdleTimerApplication()
    let idleTimer = IdleTimer(application: application)
    let deckWindow = UUID()
    let anotherWindow = UUID()
    idleTimer.keepAwake(true, owner: deckWindow)
    idleTimer.keepAwake(true, owner: anotherWindow)
    #expect(application.isIdleTimerDisabled)
    idleTimer.keepAwake(false, owner: deckWindow)
    #expect(application.isIdleTimerDisabled)
    idleTimer.keepAwake(false, owner: anotherWindow)
    #expect(!application.isIdleTimerDisabled)
    application.isIdleTimerDisabled = true
    idleTimer.keepAwake(true, owner: deckWindow)
    idleTimer.keepAwake(false, owner: deckWindow)
    #expect(application.isIdleTimerDisabled)
}

@MainActor
@Test func deckPresentationPreservesAllSlotsAndStablePositions() throws {
    let date = Date(timeIntervalSince1970: 100)
    for (rows, columns) in [(3, 5), (4, 8), (8, 8)] {
        let layout = try GridLayout(rows: rows, columns: columns)
        let deck = try Deck(
            id: DeckID(), profileID: ProfileID(), name: "Presentation", layout: layout, createdAt: date, updatedAt: date
        )
        let position = try GridPosition(row: rows - 1, column: columns - 1)
        let button = try DeckButton(
            id: ButtonID(), deckID: deck.id, title: "Last tile", position: position, appearance: ButtonAppearance()
        )
        let display = try DeckDisplay(deck: deck, buttons: [button])
        let slots = try SDDeckSlot.slots(in: display.board.layout, occupied: [
            SDDeckSlot(position: position, buttonID: button.id),
        ])
        #expect(slots.count == rows * columns)
        #expect(slots.last?.position == position)
        #expect(slots.last?.buttonID == button.id)
        #expect(display.buttons[button.id] == button)
    }
}

@Test func tileEditorAssignsAndClearsOnlyTheTypedAudioBinding() throws {
    let deck = DeckID()
    let position = try GridPosition(row: 0, column: 0)
    let legacy = try ActionBinding(
        id: ActionBindingID(), typeID: #require(ActionTypeID(rawValue: "softdeck.actions.keyboardshortcut")),
        trigger: .press, configuration: ActionConfiguration(), executionOrder: 0, isEnabled: false
    )
    let original = try DeckButton(
        id: ButtonID(), deckID: deck, title: "Audio", position: position, appearance: ButtonAppearance(),
        bindings: [legacy]
    )
    var draft = TileDraft(deckID: deck, position: position, button: original)
    #expect(draft.audio == nil)
    draft.audio = .volumeDown
    let assigned = try draft.input().bindings
    #expect(assigned.contains(legacy))
    let audio = try #require(assigned.first(where: { $0.isEnabled }))
    #expect(ControlAudioAction(bindingID: audio.typeID.rawValue) == .volumeDown)
    #expect(audio.executionOrder != legacy.executionOrder)
    draft.audio = nil
    #expect(try draft.input().bindings == [legacy])
}

@MainActor
@Test func macroQueueRejectsDuplicatesAndCancelsQueuedWork() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let dependencies = try ApplicationFixture().dependencies
    let library = LibraryModel(store: store, dependencies: dependencies)
    let policy = try ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(60)))
    let first = try MacroDefinition(id: MacroID(), name: "First", steps: [.delay(.seconds(50))],
                                    executionPolicy: policy, failurePolicy: .stopOnFailure)
    let second = try MacroDefinition(id: MacroID(), name: "Second", steps: [.delay(.seconds(10))],
                                     executionPolicy: policy, failurePolicy: .stopOnFailure)
    try await store.saveMacro(first)
    try await store.saveMacro(second)
    library.macros.setForeground(true)
    defer { library.macros.setForeground(false) }
    #expect(await library.macros.enqueue(first.id, library: library))
    #expect(await !library.macros.enqueue(first.id, library: library))
    #expect(await library.macros.enqueue(second.id, library: library))
    let queued = try #require(library.macros.pending.first)
    #expect(queued.run.macroID == second.id)
    library.macros.cancel(queued.id)
    #expect(library.macros.pending.isEmpty)
    #expect(library.macros.current?.run.macroID == first.id)
}

private actor ResourceFixtureStorage: SecureStorage {
    private var records: [SecureStorageKey: Data] = [:]
    func read(_ key: SecureStorageKey) -> Data? { records[key] }
    func write(_ bytes: Data, for key: SecureStorageKey) { records[key] = bytes }
    func remove(_ key: SecureStorageKey) { records.removeValue(forKey: key) }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["SOFTDECK_IOS_RESOURCE_INVITATION"] != nil))
func physicalIOSDownloadsAndOpensAnApprovedResource() async throws {
    let env = ProcessInfo.processInfo.environment
    let host = try #require(env["SOFTDECK_IOS_RESOURCE_HOST"])
    let pairingPort = try #require(env["SOFTDECK_IOS_PAIRING_PORT"])
    let controlPort = try #require(env["SOFTDECK_IOS_CONTROL_PORT"])
    let invite = try PairingInvitation(text: #require(env["SOFTDECK_IOS_RESOURCE_INVITATION"]))
    let endpoint = try PairingBonjour.manual(host: host, port: pairingPort)
    let store = ResourceFixtureStorage()
    let local = try await PairingIdentityStore(storage: store, namespace: "resource-lan-test").load(
        name: "SoftDeck iPhone LAN Test", platform: .iOS, appVersion: "0.18.0", hasExistingTrust: false
    )
    let trust = PairingTrustStore(storage: store, namespace: "resource-lan-test")
    let peer = try await PairingClient().pair(endpoint: endpoint, invitation: invite, identity: local, trust: trust) {
        $0.code.count == 6
    }
    let expected = try #require(try await trust.trustedPeer(peer.id))
    let control = try ControlDiscovery.manualIPv4(host: host, port: controlPort)
    let connected = AsyncStream<ControlRequests>.makeStream(bufferingPolicy: .bufferingNewest(1))

    try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask {
            defer { connected.continuation.finish() }
            try await ControlClient().run(endpoint: control, expected: expected, local: local, trust: trust) {
                if case let .connected(_, _, requests) = $0 { connected.continuation.yield(requests) }
            }
        }
        group.addTask {
            for await requests in connected.stream {
                if peer.platform == .windows {
                    guard case let .resources(resources) = try await requests.request(.resourceList),
                          let resource = resources.first else { throw ControlFailure.invalidMessage }
                    #expect(resource.agentID == peer.id && resource.kind == .file)
                    guard case let .studioDeck(published) = try await requests.request(.studioDeck) else {
                        throw ControlFailure.invalidMessage
                    }
                    let deck = try DeckDocument.importing(published.document, allowing: [], portableResources: true)
                    let binding = try #require(deck.buttons.first?.bindings.compactMap(ResourceBinding.init).first)
                    #expect(published.revision == 1 && deck.deck.id == published.deck)
                    #expect(binding.agentID == peer.id && binding.resourceID == resource.id)
                    try await requests.openResource(binding)
                    return
                }
                guard case let .studioDeck(published) = try await requests.request(.studioDeck),
                      case let .resources(resources) = try await requests.request(.resourceList)
                else { throw ControlFailure.invalidMessage }
                let deck = try DeckDocument.importing(published.document, allowing: [], portableResources: true)
                let binding = try #require(deck.buttons.first?.bindings.compactMap(ResourceBinding.init).first)
                #expect(published.revision == 7 && resources.first?.id == binding.resourceID)
                let library = try await SwiftDataLibrary.open(inMemory: true)
                let profile = try await library.saveWorkspaceProfile(previous: nil, name: "LAN Test",
                                                                      description: nil, appearance: nil)
                #expect(try await library.applyStudioPublication(deck, revision: published.revision,
                                                                  agent: peer.id, followIn: profile.id))
                let local = try #require(try await library.settings().activeDeckID)
                let before = try await library.deckDocument(id: local)
                guard case let .studioDeck(next) = try await requests.request(.studioDeck) else {
                    throw ControlFailure.invalidMessage
                }
                #expect(next.deck == published.deck && next.revision == 8)
                let updated = try DeckDocument.importing(next.document, allowing: [], portableResources: true)
                #expect(try await library.applyStudioPublication(updated, revision: next.revision, agent: peer.id))
                let after = try await library.deckDocument(id: local)
                #expect(after.buttons.first?.id == before.buttons.first?.id)
                #expect(after.buttons.first?.title == "Updated Fixture Document")
                try await requests.openResource(binding)
                return
            }
            throw ControlFailure.sessionClosed
        }
        group.addTask {
            try await Task.sleep(for: .seconds(25))
            throw ControlFailure.requestTimeout
        }
        defer { group.cancelAll() }
        try await group.next()
    }
}
