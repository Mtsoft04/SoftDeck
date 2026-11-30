import SoftDeckModels

struct DeckRecords: Sendable {
    var profileRecords: [ProfileID: Profile] = [:]
    var deckRecords: [DeckID: Deck] = [:]
    var buttonRecords: [ButtonID: DeckButton] = [:]

    func profile(id: ProfileID) -> Profile? {
        profileRecords[id]
    }

    func profiles() -> [Profile] {
        profileRecords.values.sorted { ($0.sortOrder, $0.id.rawValue) < ($1.sortOrder, $1.id.rawValue) }
    }

    mutating func createProfile(_ profile: Profile) throws {
        try Task.checkCancellation()
        guard profileRecords[profile.id] == nil else { throw RepositoryFailure.alreadyExists }
        profileRecords[profile.id] = profile
    }

    mutating func updateProfile(_ profile: Profile, replacing previous: Profile) throws {
        try Task.checkCancellation()
        guard let current = profileRecords[profile.id] else { throw RepositoryFailure.notFound }
        guard previous == current else { throw RepositoryFailure.conflict }
        guard profile.createdAt == current.createdAt, profile.updatedAt >= current.updatedAt else {
            throw DomainError.invalidTimestamp
        }
        profileRecords[profile.id] = profile
    }

    mutating func deleteProfile(id: ProfileID) throws {
        try Task.checkCancellation()
        guard profileRecords[id] != nil else { throw RepositoryFailure.notFound }
        guard !deckRecords.values.contains(where: { $0.profileID == id }) else {
            throw RepositoryFailure.ownedRecordsExist
        }
        profileRecords.removeValue(forKey: id)
    }

    func deck(id: DeckID) -> Deck? {
        deckRecords[id]
    }

    func decks(profileID: ProfileID) throws -> [Deck] {
        guard profileRecords[profileID] != nil else { throw RepositoryFailure.notFound }
        return deckRecords.values.filter { $0.profileID == profileID }
            .sorted { ($0.sortOrder, $0.id.rawValue) < ($1.sortOrder, $1.id.rawValue) }
    }

    mutating func createDeck(_ deck: Deck) throws {
        try Task.checkCancellation()
        guard deckRecords[deck.id] == nil else { throw RepositoryFailure.alreadyExists }
        guard profileRecords[deck.profileID] != nil else { throw RepositoryFailure.invalidOwner }
        deckRecords[deck.id] = deck
    }

    mutating func updateDeck(_ deck: Deck, replacing previous: Deck) throws {
        try Task.checkCancellation()
        guard let current = deckRecords[deck.id] else { throw RepositoryFailure.notFound }
        guard previous == current else { throw RepositoryFailure.conflict }
        guard deck.profileID == current.profileID else { throw RepositoryFailure.invalidOwner }
        guard deck.createdAt == current.createdAt, deck.updatedAt >= current.updatedAt else {
            throw DomainError.invalidTimestamp
        }
        guard buttonRecords.values.allSatisfy({ $0.deckID != deck.id || deck.layout.contains($0.position) }) else {
            throw RepositoryFailure.positionOutsideGrid
        }
        deckRecords[deck.id] = deck
    }

    mutating func deleteDeck(id: DeckID) throws {
        try Task.checkCancellation()
        guard deckRecords[id] != nil else { throw RepositoryFailure.notFound }
        guard !buttonRecords.values.contains(where: { $0.deckID == id }) else {
            throw RepositoryFailure.ownedRecordsExist
        }
        deckRecords.removeValue(forKey: id)
    }

    func button(id: ButtonID) -> DeckButton? {
        buttonRecords[id]
    }

    func buttons(deckID: DeckID) throws -> [DeckButton] {
        guard deckRecords[deckID] != nil else { throw RepositoryFailure.notFound }
        return buttonRecords.values.filter { $0.deckID == deckID }
            .sorted { ($0.position.row, $0.position.column) < ($1.position.row, $1.position.column) }
    }

    mutating func createButton(_ button: DeckButton) throws {
        try Task.checkCancellation()
        guard buttonRecords[button.id] == nil else { throw RepositoryFailure.alreadyExists }
        try validatePlacement(button)
        buttonRecords[button.id] = button
    }

    mutating func updateButton(_ button: DeckButton, replacing previous: DeckButton) throws {
        try Task.checkCancellation()
        guard let current = buttonRecords[button.id] else { throw RepositoryFailure.notFound }
        guard previous == current else { throw RepositoryFailure.conflict }
        guard button.deckID == current.deckID else { throw RepositoryFailure.invalidOwner }
        try validatePlacement(button)
        buttonRecords[button.id] = button
    }

    mutating func moveButton(id: ButtonID, to position: GridPosition) throws -> DeckButton {
        try Task.checkCancellation()
        guard let current = buttonRecords[id] else { throw RepositoryFailure.notFound }
        let moved = try current.moved(to: position)
        try validatePlacement(moved)
        buttonRecords[id] = moved
        return moved
    }

    mutating func deleteButton(id: ButtonID) throws {
        try Task.checkCancellation()
        guard buttonRecords.removeValue(forKey: id) != nil else { throw RepositoryFailure.notFound }
    }

    private func validatePlacement(_ button: DeckButton) throws {
        guard let deck = deckRecords[button.deckID] else { throw RepositoryFailure.invalidOwner }
        guard deck.layout.contains(button.position) else { throw RepositoryFailure.positionOutsideGrid }
        guard !buttonRecords.values.contains(where: {
            $0.id != button.id && $0.deckID == button.deckID && $0.position == button.position
        }) else { throw RepositoryFailure.positionOccupied }
    }

    mutating func deleteProfileContents(id: ProfileID) throws {
        try Task.checkCancellation()
        guard profileRecords[id] != nil else { throw RepositoryFailure.notFound }
        let owned = Set(deckRecords.values.filter { $0.profileID == id }.map(\.id))
        buttonRecords = buttonRecords.filter { !owned.contains($0.value.deckID) }
        deckRecords = deckRecords.filter { !owned.contains($0.key) }
        profileRecords.removeValue(forKey: id)
    }
}
