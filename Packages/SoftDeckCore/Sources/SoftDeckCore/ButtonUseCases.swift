import SoftDeckModels

public struct DeckButtonInput: Sendable {
    public let title: String
    public let position: GridPosition
    public let appearance: ButtonAppearance
    public let isEnabled: Bool
    public let bindings: [ActionBinding]

    public init(
        title: String, position: GridPosition, appearance: ButtonAppearance, isEnabled: Bool = true,
        bindings: [ActionBinding] = []
    ) {
        self.title = title
        self.position = position
        self.appearance = appearance
        self.isEnabled = isEnabled
        self.bindings = bindings
    }

    func button(id: ButtonID, deckID: DeckID) throws -> DeckButton {
        try DeckButton(
            id: id, deckID: deckID, title: title, position: position, appearance: appearance,
            isEnabled: isEnabled, bindings: bindings
        )
    }
}

public struct ButtonUseCases: Sendable {
    private let repository: any ButtonRepository
    private let context: MutationContext

    public init(repository: any ButtonRepository, context: MutationContext) {
        self.repository = repository
        self.context = context
    }

    public func addDeckButton(deckID: DeckID, input: DeckButtonInput) async throws -> DeckButton {
        let button = try input.button(id: context.identifiers.next(), deckID: deckID)
        try await repository.createButton(button)
        await context.events.publish(.buttonUpdated(button.id))
        return button
    }

    public func updateDeckButton(
        id: ButtonID, input: DeckButtonInput, expected: DeckButton? = nil
    ) async throws -> DeckButton {
        guard let current = try await repository.button(id: id) else { throw RepositoryFailure.notFound }
        if let expected, current != expected {
            throw RepositoryFailure.conflict
        }
        let button = try input.button(id: id, deckID: current.deckID)
        try await repository.updateButton(button, replacing: current)
        await context.events.publish(.buttonUpdated(id))
        return button
    }

    public func removeDeckButton(id: ButtonID) async throws {
        try await repository.deleteButton(id: id)
        await context.events.publish(.buttonRemoved(id))
    }

    public func moveDeckButton(id: ButtonID, to position: GridPosition) async throws -> DeckButton {
        let button = try await repository.moveButton(id: id, to: position)
        await context.events.publish(.buttonUpdated(id))
        return button
    }
}
