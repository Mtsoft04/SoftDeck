import SoftDeckModels

/// All owned records share one actor so integrity checks and changes are atomic.
public actor InMemoryRepositories: ProfileRepository, DeckRepository, ButtonRepository {
    private var records = DeckRecords()
    private var deviceRecords: [DeviceID: Device] = [:]
    private var macroRecords: [MacroID: MacroDefinition] = [:]
    private var settingsRecord: ApplicationSettings

    public init(settings: ApplicationSettings = ApplicationSettings()) {
        settingsRecord = settings
    }

    public func profile(id: ProfileID) -> Profile? {
        records.profile(id: id)
    }

    public func profiles() -> [Profile] {
        records.profiles()
    }

    public func createProfile(_ profile: Profile) throws {
        try records.createProfile(profile)
    }

    public func updateProfile(_ profile: Profile, replacing previous: Profile) throws {
        try records.updateProfile(profile, replacing: previous)
    }

    public func deleteProfile(id: ProfileID) throws {
        try records.deleteProfile(id: id)
    }

    public func deck(id: DeckID) -> Deck? {
        records.deck(id: id)
    }

    public func decks(profileID: ProfileID) throws -> [Deck] {
        try records.decks(profileID: profileID)
    }

    public func createDeck(_ deck: Deck) throws {
        try records.createDeck(deck)
    }

    public func updateDeck(_ deck: Deck, replacing previous: Deck) throws {
        try records.updateDeck(deck, replacing: previous)
    }

    public func deleteDeck(id: DeckID) throws {
        try records.deleteDeck(id: id)
    }

    public func button(id: ButtonID) -> DeckButton? {
        records.button(id: id)
    }

    public func buttons(deckID: DeckID) throws -> [DeckButton] {
        try records.buttons(deckID: deckID)
    }

    public func createButton(_ button: DeckButton) throws {
        try records.createButton(button)
    }

    public func updateButton(_ button: DeckButton, replacing previous: DeckButton) throws {
        try records.updateButton(button, replacing: previous)
    }

    public func moveButton(id: ButtonID, to position: GridPosition) throws -> DeckButton {
        try records.moveButton(id: id, to: position)
    }

    public func deleteButton(id: ButtonID) throws {
        try records.deleteButton(id: id)
    }

    public func device(id: DeviceID) -> Device? {
        deviceRecords[id]
    }

    public func knownDevices() -> [Device] {
        deviceRecords.values.sorted {
            ($0.lastSeenAt, $0.id.rawValue) > ($1.lastSeenAt, $1.id.rawValue)
        }
    }

    public func saveKnownDevice(_ device: Device) throws {
        try Task.checkCancellation()
        guard deviceRecords[device.id].map({ $0.lastSeenAt <= device.lastSeenAt }) ?? true else {
            throw RepositoryFailure.conflict
        }
        deviceRecords[device.id] = device
    }

    public func forgetDevice(id: DeviceID) throws {
        try Task.checkCancellation()
        guard deviceRecords.removeValue(forKey: id) != nil else { throw RepositoryFailure.notFound }
    }

    public func settings() -> ApplicationSettings {
        settingsRecord
    }

    public func saveSettings(_ settings: ApplicationSettings) throws {
        try Task.checkCancellation()
        settingsRecord = settings
    }

    public func macro(id: MacroID) -> MacroDefinition? {
        macroRecords[id]
    }

    public func macros() -> [MacroDefinition] {
        macroRecords.values.sorted { $0.id.rawValue < $1.id.rawValue }
    }

    public func saveMacro(_ macro: MacroDefinition) throws {
        try Task.checkCancellation()
        var proposed = macroRecords
        proposed[macro.id] = macro
        try MacroGraph.validate(proposed)
        macroRecords = proposed
    }

    public func deleteMacro(id: MacroID) throws {
        try Task.checkCancellation()
        guard macroRecords[id] != nil else { throw RepositoryFailure.notFound }
        guard !macroRecords.values.contains(where: { $0.referencedMacros.contains(id) }) else {
            throw RepositoryFailure.ownedRecordsExist
        }
        macroRecords.removeValue(forKey: id)
    }
}

extension InMemoryRepositories: SoftDeckModels.DeviceRepository, SettingsRepository, MacroRepository {}
