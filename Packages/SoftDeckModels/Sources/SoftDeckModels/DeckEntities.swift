import Foundation

public struct Profile: Identifiable, Equatable, Sendable {
    public let id: ProfileID
    public let name: String
    public let description: String
    public let icon: IconReference?
    public let sortOrder: Int
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: ProfileID, name: String, description: String = "", icon: IconReference? = nil,
        sortOrder: Int = 0, createdAt: Date, updatedAt: Date
    ) throws {
        guard description.utf8.count <= 2048 else { throw DomainError.invalidText }
        try DomainValidation.timestamps(from: createdAt, through: updatedAt)
        self.id = id
        self.name = try DomainValidation.name(name)
        self.description = description
        self.icon = icon
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct Deck: Identifiable, Equatable, Sendable {
    public let id: DeckID
    public let profileID: ProfileID
    public let name: String
    public let layout: GridLayout
    public let sortOrder: Int
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: DeckID, profileID: ProfileID, name: String, layout: GridLayout,
        sortOrder: Int = 0, createdAt: Date, updatedAt: Date
    ) throws {
        try DomainValidation.timestamps(from: createdAt, through: updatedAt)
        self.id = id
        self.profileID = profileID
        self.name = try DomainValidation.name(name)
        self.layout = layout
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct DeckButton: Identifiable, Equatable, Sendable {
    public let id: ButtonID
    public let deckID: DeckID
    public let title: String
    public let position: GridPosition
    public let appearance: ButtonAppearance
    public let isEnabled: Bool
    public let bindings: [ActionBinding]

    public init(
        id: ButtonID, deckID: DeckID, title: String, position: GridPosition,
        appearance: ButtonAppearance, isEnabled: Bool = true, bindings: [ActionBinding] = []
    ) throws {
        guard bindings.count <= 32, Set(bindings.map(\.id)).count == bindings.count,
              Set(bindings.map(\.executionOrder)).count == bindings.count
        else { throw DomainError.invalidBindings }
        self.id = id
        self.deckID = deckID
        self.title = try DomainValidation.name(title)
        self.position = position
        self.appearance = appearance
        self.isEnabled = isEnabled
        self.bindings = bindings.sorted { $0.executionOrder < $1.executionOrder }
    }

    public func moved(to position: GridPosition) throws -> Self {
        try Self(
            id: id, deckID: deckID, title: title, position: position,
            appearance: appearance, isEnabled: isEnabled, bindings: bindings
        )
    }
}
