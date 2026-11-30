import SoftDeckModels

public struct DeckInput: Sendable {
    public let name: String
    public let layout: GridLayout
    public let sortOrder: Int

    public init(name: String, layout: GridLayout, sortOrder: Int = 0) {
        self.name = name
        self.layout = layout
        self.sortOrder = sortOrder
    }
}

public struct DeckUseCases: Sendable {
    private let repository: any DeckRepository
    private let context: MutationContext

    public init(repository: any DeckRepository, context: MutationContext) {
        self.repository = repository
        self.context = context
    }

    public func createDeck(profileID: ProfileID, input: DeckInput) async throws -> Deck {
        let now = context.clock.now()
        let deck = try Deck(
            id: context.identifiers.next(), profileID: profileID, name: input.name, layout: input.layout,
            sortOrder: input.sortOrder, createdAt: now, updatedAt: now
        )
        try await repository.createDeck(deck)
        await context.events.publish(.deckCreated(deck.id))
        return deck
    }

    public func updateDeck(id: DeckID, input: DeckInput) async throws -> Deck {
        guard let current = try await repository.deck(id: id) else { throw RepositoryFailure.notFound }
        let deck = try Deck(
            id: id, profileID: current.profileID, name: input.name, layout: input.layout, sortOrder: input.sortOrder,
            createdAt: current.createdAt, updatedAt: max(current.updatedAt, context.clock.now())
        )
        try await repository.updateDeck(deck, replacing: current)
        await context.events.publish(.deckUpdated(id))
        return deck
    }

    public func deleteDeck(id: DeckID) async throws {
        try await repository.deleteDeck(id: id)
        await context.events.publish(.deckDeleted(id))
    }

    public func listDecks(profileID: ProfileID) async throws -> [Deck] {
        try await repository.decks(profileID: profileID)
    }
}
