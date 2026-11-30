import Foundation
import Observation
import SoftDeckCore
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage

struct ProfileSummary: Identifiable {
    let profile: Profile
    let decks: [Deck]
    let buttons: [DeckButton]
    let folders: [Folder]

    var buttonCount: Int {
        buttons.count
    }

    var id: ProfileID {
        profile.id
    }
}

struct DeckDisplay {
    let deck: Deck
    let buttons: [ButtonID: DeckButton]
    let board: SDDeckBoard
    let images: [String: Data]

    init(deck: Deck, buttons: [DeckButton], images: [String: Data] = [:]) throws {
        self.images = images
        self.deck = deck
        let slots = buttons.map { SDDeckSlot(position: $0.position, buttonID: $0.id) }
        board = try SDDeckBoard(layout: deck.layout, occupied: slots)
        self.buttons = Dictionary(uniqueKeysWithValues: buttons.map { ($0.id, $0) })
    }

    func grid(preferences: DeckPreferences) throws -> SDGridLayout {
        let radius = SDRadius(rawValue: CGFloat(preferences.radius)) ?? .large
        return try SDGridLayout(
            layout: deck.layout, spacing: CGFloat(preferences.spacing), radius: radius,
            minimum: SDSize.deckComfortable, columnLimit: preferences.columns
        )
    }
}

extension ActionBinding {
    var configuredAudio: ControlAudioAction? {
        guard isEnabled, trigger == .press, configuration.values.isEmpty else { return nil }
        return ControlAudioAction(bindingID: typeID.rawValue)
    }
}

enum DeckNotice: Equatable {
    case disconnected
    case saved
    case unavailable
    case executed
    case actionError(ControlFailure)
}

@MainActor
@Observable
final class LibraryModel {
    let dependencies: AppDependencies
    let home: HomeModel
    let control: MobileControlModel
    let store: SwiftDataLibrary
    let macros: MacroController
    let integrations: IntegrationController
    let plugins: PluginController
    private(set) var editingDeck: DeckID?
    private(set) var workspace = WorkspacePreferences()
    var backStack: [DeckID] = []

    private(set) var profiles: [ProfileSummary] = []
    private(set) var selection: DeckDisplay?
    private(set) var settings = ApplicationSettings()
    private(set) var busy = false
    private(set) var notice: DeckNotice?
    private(set) var selectedTile: ButtonID?
    private(set) var tileState: SDDeckState = .normal
    var problem: String?
    private(set) var studioFollowConflict = false

    init(store: SwiftDataLibrary, dependencies: AppDependencies) {
        self.store = store
        macros = MacroController(store: store)
        integrations = IntegrationController(store: store, credentials: dependencies.credentials)
        plugins = PluginController(store: store, hostVersion: dependencies.configuration.version.version)
        self.dependencies = dependencies
        let homeModel = dependencies.makeHomeModel()
        home = homeModel
        control = MobileControlModel(dependencies: dependencies, home: homeModel)
    }

    func reload() async throws {
        let loaded = try await dependencies.services.settings.getApplicationSettings()
        let preferences = try await store.workspace()
        let summaries = try await store.profileLibrary().map {
            ProfileSummary(profile: $0.profile, decks: $0.decks, buttons: $0.buttons, folders: $0.folders)
        }
        let eligible = summaries.filter { preferences.profiles[$0.id]?.disabled != true }
        let profile = eligible.first(where: { $0.id == loaded.activeProfileID })
            ?? eligible.first(where: { $0.id == preferences.defaultProfile }) ?? eligible.first
        let prefs = profile.flatMap { preferences.profiles[$0.id] }
        let deck = profile?.decks.first(where: { $0.id == loaded.activeDeckID })
            ?? profile?.decks.first(where: { $0.id == prefs?.defaultDeck })
            ?? rootDeck(for: profile, using: preferences)
        let display: DeckDisplay?
        if let deck {
            let document = try await store.deckDocument(id: deck.id)
            display = try DeckDisplay(deck: document.deck, buttons: document.buttons, images: document.images)
        } else {
            display = nil
        }
        var repaired = loaded
        repaired.activeProfileID = profile?.id
        repaired.activeDeckID = deck?.id
        if repaired != loaded {
            try await dependencies.services.settings.updateApplicationSettings(repaired)
        }
        try Task.checkCancellation()
        if selection?.deck.id != display?.deck.id {
            clearNotice()
        }
        workspace = preferences
        profiles = summaries
        selection = display
        settings = repaired
    }

    func changeSettings(_ edit: (inout ApplicationSettings) throws -> Void) async -> Bool {
        await run {
            var value = settings
            try edit(&value)
            try await dependencies.services.settings.updateApplicationSettings(value)
            settings = value
        }
    }

    func saveProfile(
        name: String, original: Profile?, description: String? = nil, appearance: ProfileAppearanceEdit? = nil
    ) async -> Bool {
        await run {
            let updated = try await store.saveWorkspaceProfile(
                previous: original, name: name, description: description, appearance: appearance
            )
            let event: DomainEvent = original == nil ? .profileCreated(updated.id) : .profileUpdated(updated.id)
            await dependencies.events.publish(event)
            try await reload()
        }
    }

    func deleteProfile(id: ProfileID) async {
        _ = await run {
            try await store.deleteProfileAndContents(id: id)
            await dependencies.events.publish(.profileDeleted(id))
            try await reload()
        }
    }

    @discardableResult
    func createDeck(profile owner: ProfileID? = nil, name: String? = nil) async -> DeckID? {
        var created: DeckID?
        _ = await run {
            guard let profile = owner ?? settings.activeProfileID else { throw RepositoryFailure.notFound }
            let input = try DeckInput(name: name ?? localized("My Deck"), layout: GridLayout(rows: 3, columns: 4))
            created = try await dependencies.services.decks.createDeck(profileID: profile, input: input).id
            try await reload()
        }
        return created
    }

    func saveTile(_ draft: TileDraft) async -> Bool {
        await run {
            let input = try draft.input()
            let button: DeckButton = if let original = draft.original {
                try await dependencies.services.buttons.updateDeckButton(
                    id: original.id, input: input, expected: original
                )
            } else {
                try await dependencies.services.buttons.addDeckButton(deckID: draft.deckID, input: input)
            }
            try await reload()
            selectedTile = button.id
            tileState = .success
            notice = .saved
            SDHaptics(output: SDPlatformHaptics()).play(.success, enabled: settings.hapticsEnabled)
        }
    }

    func suspendControl(for deck: DeckID) {
        editingDeck = deck
        macros.editorOpened()
        clearNotice()
    }

    func resumeControl(for deck: DeckID) {
        if editingDeck == deck {
            editingDeck = nil
        }
    }

    func editorDocument(_ deck: DeckID) async throws -> DeckDocument {
        try await store.deckDocument(id: deck)
    }

    func saveEditorDocument(_ document: DeckDocument, replacing expected: DeckDocument) async -> Bool {
        await run {
            try await store.saveDeckDocument(document, replacing: expected)
            await dependencies.events.publish(.deckUpdated(document.deck.id))
            try await reload()
        }
    }

    func insertEditorDocument(_ document: DeckDocument) async -> Bool {
        await run {
            try await store.insertDeckDocument(document, activate: true)
            await dependencies.events.publish(.deckCreated(document.deck.id))
            await dependencies.events.publish(.activeProfileChanged(document.deck.profileID))
            await dependencies.events.publish(.activeDeckChanged(document.deck.id))
            try await reload()
        }
    }

    func syncFollowedStudioDecks(from agent: DeviceID) async {
        while !Task.isCancelled && control.selected == agent && control.phase == .connected {
            if !busy, editingDeck == nil {
                do {
                    if try await store.hasStudioFollow(from: agent) {
                        let snapshot = try await control.requestStudioDeck()
                        let source = try await StudioDocumentDecoder().decode(snapshot)
                        try Task.checkCancellation()
                        if control.selected == agent, control.phase == .connected, !busy, editingDeck == nil,
                           try await store.applyStudioPublication(source, revision: snapshot.revision, agent: agent) {
                            studioFollowConflict = false
                            try await reload()
                        }
                    }
                } catch RepositoryFailure.conflict {
                    studioFollowConflict = true
                } catch is CancellationError {
                    return
                } catch {
                    // The last authorized revision stays available while the Agent is unreachable or sharing is off.
                }
            }
            do { try await Task.sleep(for: .seconds(15)) }
            catch { return }
        }
    }

    func followStudioDeck(_ document: DeckDocument, revision: Int, agent: DeviceID) async -> Bool {
        guard let profile = settings.activeProfileID else { return false }
        return await run {
            _ = try await store.applyStudioPublication(document, revision: revision, agent: agent, followIn: profile)
            studioFollowConflict = false
            try await reload()
        }
    }

    func stopFollowingStudioDeck(_ deck: DeckID) async -> Bool {
        await run {
            try await store.stopStudioFollow(deck)
            studioFollowConflict = false
        }
    }

    func tapTile(_ button: DeckButton) async {
        guard editingDeck == nil, !busy, button.isEnabled else { return }
        if let reference = button.bindings.lazy.compactMap(PluginActionReference.init(binding:)).first {
            await activatePlugin(reference, button: button.id)
            return
        }
        if let integration = button.bindings.lazy.compactMap(IntegrationID.init(binding:)).first {
            integrations.requestReview(integration)
            return
        }
        if let macro = button.bindings.lazy.compactMap(MacroID.init(binding:)).first {
            selectedTile = button.id
            if await macros.enqueue(macro, library: self) {
                notice = nil
                tileState = .selected
            } else {
                notice = .unavailable
                tileState = .error
            }
            return
        }
        if let local = button.bindings.lazy.compactMap(LocalNavigation.init(binding:)).first {
            await navigate(local)
            return
        }
        selectedTile = button.id
        tileState = .loading
        busy = true
        defer { busy = false }
        let command = button.bindings.lazy.compactMap(\.configuredAudio).first
        let resource = button.bindings.lazy.filter { $0.isEnabled && $0.trigger == .press }
            .compactMap(ResourceBinding.init).first { $0.agentID == control.selected }
        guard command != nil || resource != nil else {
            notice = control.phase == .connected ? .unavailable : .disconnected
            tileState = .error
            return
        }
        notice = nil
        do {
            if let resource { try await control.openResource(resource) }
            else if let command { try await control.executeAudio(command) }
            try Task.checkCancellation()
        } catch is CancellationError {
            tileState = .normal
            return
        } catch {
            notice = error as? ControlFailure == .sessionClosed ? .disconnected :
                .actionError((error as? ControlFailure) ?? .internalError)
            tileState = .error
            return
        }
        notice = .executed
        tileState = .success
        SDHaptics(output: SDPlatformHaptics()).play(.success, enabled: settings.hapticsEnabled)
    }

    func inspectTile(_ id: ButtonID) {
        guard !busy else { return }
        selectedTile = id
        tileState = .selected
        notice = .unavailable
    }

    func clearNotice() {
        notice = nil
        selectedTile = nil
        tileState = .normal
    }

    func run(_ action: () async throws -> Void) async -> Bool {
        guard !busy else { return false }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            try await action()
            return true
        } catch is CancellationError {
            return false
        } catch {
            dependencies.logger.record(.localOperationFailed)
            problem = friendlyMessage(error)
            return false
        }
    }

    func friendlyMessage(_ error: any Error) -> String {
        if (error as? WorkspaceError) == .invalidHierarchy {
            return localized("This folder move would create an invalid hierarchy.")
        }
        if (error as? WorkspaceError) == .deckInUse {
            return localized("Remove this deck’s navigation links and assignments before moving it.")
        }
        if error is LocalLibraryError {
            return localized("The library could not be saved. Please try again.")
        }
        if (error as? RepositoryFailure) == .conflict {
            return localized("This deck changed elsewhere. Reopen it before saving.")
        }
        if (error as? RepositoryFailure) == .notFound {
            return localized("This item is no longer available.")
        }
        return localized(ApplicationProblem(error)?.message ?? "Something went wrong.")
    }
}

private extension LibraryModel {
    func activatePlugin(_ reference: PluginActionReference, button: ButtonID) async {
        busy = true
        defer { busy = false }
        selectedTile = button
        tileState = .loading
        notice = nil
        let status = await plugins.runFromDeck(reference, library: self)
        switch status {
        case .succeeded:
            tileState = .success
            notice = .executed
            SDHaptics(output: SDPlatformHaptics()).play(.success, enabled: settings.hapticsEnabled)
        case .reviewRequired:
            tileState = .selected
        case .failed, .cancelled:
            tileState = .error
            notice = .unavailable
        }
    }
}
