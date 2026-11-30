import Foundation
import SoftDeckModels
import SoftDeckStorage

enum StarterTemplates {
    private struct Template: Decodable {
        let name: String
        let symbol: String
        let tiles: [Tile]
    }

    private struct Tile: Decodable {
        let title: String
        let symbol: String
        let action: ActionType
    }

    static func load(from url: URL?) async throws -> InitialLibrary {
        try await withThrowingTaskGroup(of: InitialLibrary.self) { group in
            group.addTask {
                guard let url else { throw LocalLibraryError.invalidArchive }
                let templates = try JSONDecoder().decode([Template].self, from: Data(contentsOf: url))
                return try assemble(templates)
            }
            guard let library = try await group.next() else { throw LocalLibraryError.invalidArchive }
            return library
        }
    }

    private static func assemble(_ templates: [Template]) throws -> InitialLibrary {
        var profiles: [Profile] = []
        var decks: [Deck] = []
        var buttons: [DeckButton] = []
        let date = Date()
        for (index, template) in templates.enumerated() {
            let profile = try Profile(
                id: ProfileID(), name: localized(template.name), description: localized("Starter template"),
                icon: IconReference(rawValue: template.symbol), sortOrder: index, createdAt: date, updatedAt: date
            )
            let deck = try Deck(
                id: DeckID(), profileID: profile.id, name: profile.name,
                layout: GridLayout(rows: max(1, (template.tiles.count + 3) / 4), columns: 4),
                createdAt: date, updatedAt: date
            )
            profiles.append(profile)
            decks.append(deck)
            buttons += try template.tiles.enumerated().map { index, tile in
                try makeButton(tile, index: index, deck: deck.id)
            }
        }
        return InitialLibrary(profiles: profiles, decks: decks, buttons: buttons)
    }

    private static func makeButton(_ tile: Tile, index: Int, deck: DeckID) throws -> DeckButton {
        guard let type = ActionTypeID(rawValue: "softdeck.actions.\(tile.action.rawValue.lowercased())") else {
            throw DomainError.invalidActionType
        }
        let binding = try ActionBinding(
            id: ActionBindingID(), typeID: type, trigger: .press, configuration: ActionConfiguration(),
            executionOrder: 0, isEnabled: false
        )
        let position = try GridPosition(row: index / 4, column: index % 4)
        return try DeckButton(
            id: ButtonID(), deckID: deck, title: localized(tile.title), position: position,
            appearance: ButtonAppearance(icon: IconReference(rawValue: tile.symbol)), bindings: [binding]
        )
    }
}
