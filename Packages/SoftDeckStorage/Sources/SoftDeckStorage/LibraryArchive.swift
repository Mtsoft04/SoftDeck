import Foundation
import SoftDeckModels

struct LocalLibraryState: Sendable {
    var records = DeckRecords()
    var workspace = WorkspaceRecords()
    var macros = MacroRecords()
    var integrations = IntegrationRecords()
    var plugins = PluginRecords()
    var studio = StudioLedger()
    var preferences = ApplicationSettings()
    var seeded = false
    var images: [String: Data] = [:]
}

struct LibraryArchive: Codable {
    let format: Int
    let seeded: Bool
    let profiles: [StoredProfile]
    let decks: [StoredDeck]
    let buttons: [StoredButton]
    let preferences: ApplicationSettings
    let images: [String: Data]?
    let workspace: WorkspaceRecords?
    let macros: MacroRecords?
    let integrations: IntegrationRecords?
    let plugins: PluginRecords?
    let studio: StudioLedger?

    init(_ state: LocalLibraryState) {
        format = 1
        workspace = state.workspace
        macros = state.macros
        integrations = state.integrations
        plugins = state.plugins
        studio = state.studio
        seeded = state.seeded
        profiles = state.records.profiles().map(StoredProfile.init)
        decks = state.records.deckRecords.values.map(StoredDeck.init)
        buttons = state.records.buttonRecords.values.map(StoredButton.init)
        preferences = state.preferences
        images = state.images.isEmpty ? nil : state.images
    }

    func restored() throws -> LocalLibraryState {
        guard format == 1 else { throw LocalLibraryError.unsupportedVersion }
        var state = LocalLibraryState()
        for entry in profiles {
            try state.records.createProfile(entry.validated())
        }
        for entry in decks {
            try state.records.createDeck(entry.validated())
        }
        for entry in buttons {
            try state.records.createButton(entry.validated())
        }
        state.preferences = preferences
        state.seeded = seeded
        state.images = images ?? [:]
        state.workspace = workspace ?? WorkspaceRecords()
        try state.workspace.validate(state.records)
        state.macros = macros ?? MacroRecords()
        try state.macros.validate()
        state.integrations = integrations ?? IntegrationRecords()
        try state.integrations.validate()
        state.plugins = plugins ?? PluginRecords()
        try state.plugins.validate()
        state.studio = studio ?? StudioLedger()
        state.studio.retain(Set(state.records.deckRecords.keys))
        return state
    }
}

struct StoredProfile: Codable {
    let id: ProfileID
    let name: String
    let description: String
    let icon: String?
    let order: Int
    let created: Date
    let updated: Date

    init(_ profile: Profile) {
        id = profile.id
        name = profile.name
        description = profile.description
        icon = profile.icon?.rawValue
        order = profile.sortOrder
        created = profile.createdAt
        updated = profile.updatedAt
    }

    func validated() throws -> Profile {
        try Profile(id: id, name: name, description: description, icon: validatedIcon(icon),
                    sortOrder: order, createdAt: created, updatedAt: updated)
    }
}

struct StoredDeck: Codable {
    let id: DeckID
    let owner: ProfileID
    let name: String
    let rows: Int
    let columns: Int
    let order: Int
    let created: Date
    let updated: Date

    init(_ deck: Deck) {
        id = deck.id
        owner = deck.profileID
        name = deck.name
        rows = deck.layout.rows
        columns = deck.layout.columns
        order = deck.sortOrder
        created = deck.createdAt
        updated = deck.updatedAt
    }

    func validated() throws -> Deck {
        try Deck(id: id, profileID: owner, name: name, layout: GridLayout(rows: rows, columns: columns),
                 sortOrder: order, createdAt: created, updatedAt: updated)
    }
}

struct StoredButton: Codable {
    let id: ButtonID
    let owner: DeckID
    let title: String
    let row: Int
    let column: Int
    let icon: String?
    let tint: UInt32?
    let enabled: Bool
    let bindings: [StoredBinding]

    init(_ button: DeckButton) {
        id = button.id
        owner = button.deckID
        title = button.title
        row = button.position.row
        column = button.position.column
        icon = button.appearance.icon?.rawValue
        tint = button.appearance.tint
        enabled = button.isEnabled
        bindings = button.bindings.map(StoredBinding.init)
    }

    func validated() throws -> DeckButton {
        try DeckButton(
            id: id, deckID: owner, title: title, position: GridPosition(row: row, column: column),
            appearance: ButtonAppearance(icon: validatedIcon(icon), tint: tint), isEnabled: enabled,
            bindings: bindings.map { try $0.validated() }
        )
    }
}

private func validatedIcon(_ rawValue: String?) throws -> IconReference? {
    guard let rawValue else { return nil }
    guard let icon = IconReference(rawValue: rawValue) else { throw DomainError.invalidIcon }
    return icon
}

struct StoredBinding: Codable {
    let id: ActionBindingID
    let type: ActionTypeID
    let trigger: ActionTrigger
    let configuration: ActionConfiguration
    let order: Int
    let enabled: Bool

    init(_ binding: ActionBinding) {
        id = binding.id
        type = binding.typeID
        trigger = binding.trigger
        configuration = binding.configuration
        order = binding.executionOrder
        enabled = binding.isEnabled
    }

    func validated() throws -> ActionBinding {
        try ActionBinding(id: id, typeID: type, trigger: trigger, configuration: configuration,
                          executionOrder: order, isEnabled: enabled)
    }
}
