public enum RepositoryFailure: String, Error, Sendable {
    case notFound = "repository.not_found"
    case alreadyExists = "repository.already_exists"
    case ownedRecordsExist = "repository.owned_records_exist"
    case invalidOwner = "repository.invalid_owner"
    case positionOccupied = "repository.position_occupied"
    case positionOutsideGrid = "repository.position_outside_grid"
    case conflict = "repository.conflict"
    case unavailable = "repository.unavailable"

    public var isRetryable: Bool {
        self == .conflict || self == .unavailable
    }
}

public protocol ProfileRepository: Sendable {
    func profile(id: ProfileID) async throws -> Profile?
    func profiles() async throws -> [Profile]
    func createProfile(_ profile: Profile) async throws
    func updateProfile(_ profile: Profile, replacing previous: Profile) async throws
    func deleteProfile(id: ProfileID) async throws
}

public protocol DeckRepository: Sendable {
    func deck(id: DeckID) async throws -> Deck?
    func decks(profileID: ProfileID) async throws -> [Deck]
    func createDeck(_ deck: Deck) async throws
    func updateDeck(_ deck: Deck, replacing previous: Deck) async throws
    func deleteDeck(id: DeckID) async throws
}

public protocol ButtonRepository: Sendable {
    func button(id: ButtonID) async throws -> DeckButton?
    func buttons(deckID: DeckID) async throws -> [DeckButton]
    func createButton(_ button: DeckButton) async throws
    func updateButton(_ button: DeckButton, replacing previous: DeckButton) async throws
    func moveButton(id: ButtonID, to position: GridPosition) async throws -> DeckButton
    func deleteButton(id: ButtonID) async throws
}

public protocol DeviceRepository: Sendable {
    func device(id: DeviceID) async throws -> Device?
    func knownDevices() async throws -> [Device]
    func saveKnownDevice(_ device: Device) async throws
    func forgetDevice(id: DeviceID) async throws
}

public protocol SettingsRepository: Sendable {
    func settings() async throws -> ApplicationSettings
    func saveSettings(_ settings: ApplicationSettings) async throws
}

public protocol MacroRepository: Sendable {
    func macro(id: MacroID) async throws -> MacroDefinition?
    func macros() async throws -> [MacroDefinition]
    func saveMacro(_ macro: MacroDefinition) async throws
    func deleteMacro(id: MacroID) async throws
}
