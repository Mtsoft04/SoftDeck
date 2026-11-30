import SoftDeckModels

extension SwiftDataLibrary: ProfileRepository, DeckRepository, ButtonRepository {
    public func profile(id: ProfileID) throws -> Profile? {
        try current().records.profile(id: id)
    }

    public func profiles() throws -> [Profile] {
        try current().records.profiles()
    }

    public func createProfile(_ profile: Profile) throws {
        try commit { try $0.records.createProfile(profile) }
    }

    public func updateProfile(_ profile: Profile, replacing previous: Profile) throws {
        try commit { try $0.records.updateProfile(profile, replacing: previous) }
    }

    public func deleteProfile(id: ProfileID) throws {
        try commit {
            try $0.records.deleteProfile(id: id)
            $0.workspace.removeReferences(profile: id, decks: [])
        }
    }

    public func deck(id: DeckID) throws -> Deck? {
        try current().records.deck(id: id)
    }

    public func decks(profileID: ProfileID) throws -> [Deck] {
        try current().records.decks(profileID: profileID)
    }

    public func createDeck(_ deck: Deck) throws {
        try commit { try $0.records.createDeck(deck) }
    }

    public func updateDeck(_ deck: Deck, replacing previous: Deck) throws {
        try commit { try $0.records.updateDeck(deck, replacing: previous) }
    }

    public func deleteDeck(id: DeckID) throws {
        try commit {
            guard !$0.workspace.folders.contains(where: { $0.deckID == id }) else {
                throw WorkspaceError.invalidReference
            }
            guard try $0.records.buttons(deckID: id).isEmpty else { throw RepositoryFailure.ownedRecordsExist }
            try $0.removeDecks([id])
        }
    }

    public func button(id: ButtonID) throws -> DeckButton? {
        try current().records.button(id: id)
    }

    public func buttons(deckID: DeckID) throws -> [DeckButton] {
        try current().records.buttons(deckID: deckID)
    }

    public func createButton(_ button: DeckButton) throws {
        try commit { try $0.records.createButton(button) }
    }

    public func updateButton(_ button: DeckButton, replacing previous: DeckButton) throws {
        try commit { try $0.records.updateButton(button, replacing: previous) }
    }

    public func moveButton(id: ButtonID, to position: GridPosition) throws -> DeckButton {
        try commit { try $0.records.moveButton(id: id, to: position) }
    }

    public func deleteButton(id: ButtonID) throws {
        try commit { try $0.records.deleteButton(id: id) }
    }
}
