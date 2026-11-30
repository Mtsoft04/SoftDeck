import Foundation
import SoftDeckModels
import SoftDeckStorage
import Testing

private struct DeckFixture {
    let store = InMemoryRepositories()
    let profile: Profile
    let deck: Deck
    let start: GridPosition
    let end: GridPosition

    init() throws {
        let date = Date(timeIntervalSince1970: 100)
        profile = try Profile(id: ProfileID(), name: "Profile", createdAt: date, updatedAt: date)
        deck = try Deck(
            id: DeckID(), profileID: profile.id, name: "Deck", layout: GridLayout(rows: 2, columns: 2),
            createdAt: date, updatedAt: date
        )
        start = try GridPosition(row: 0, column: 0)
        end = try GridPosition(row: 1, column: 1)
    }

    func prepare() async throws {
        try await store.createProfile(profile)
        try await store.createDeck(deck)
    }

    func button(at position: GridPosition) throws -> DeckButton {
        let appearance = try ButtonAppearance()
        return try DeckButton(id: ButtonID(), deckID: deck.id, title: "Key", position: position, appearance: appearance)
    }
}

@Test func memoryRepositoryRejectsOrphansAndRestrictsDeletion() async throws {
    let fixture = try DeckFixture()
    let store = fixture.store
    await #expect(throws: RepositoryFailure.invalidOwner) { try await store.createDeck(fixture.deck) }
    try await fixture.prepare()
    await #expect(throws: RepositoryFailure.ownedRecordsExist) {
        try await store.deleteProfile(id: fixture.profile.id)
    }
    let button = try fixture.button(at: fixture.start)
    try await store.createButton(button)
    await #expect(throws: RepositoryFailure.ownedRecordsExist) { try await store.deleteDeck(id: fixture.deck.id) }
    try await store.deleteButton(id: button.id)
    try await store.deleteDeck(id: fixture.deck.id)
    try await store.deleteProfile(id: fixture.profile.id)
    #expect(await store.profiles().isEmpty)
}

@Test func concurrentInsertsCannotOccupyTheSameCell() async throws {
    let fixture = try DeckFixture()
    try await fixture.prepare()
    let first = try fixture.button(at: fixture.end)
    let second = try fixture.button(at: fixture.end)
    let inserts = await withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
        for button in [first, second] {
            group.addTask { await (try? fixture.store.createButton(button)) != nil }
        }
        var results: [Bool] = []
        for await result in group {
            results.append(result)
        }
        return results
    }
    #expect(inserts.filter { $0 }.count == 1)
    #expect(try await fixture.store.buttons(deckID: fixture.deck.id).count == 1)
}

@Test func invalidResizeAndStaleUpdatesLeaveCurrentDeckUntouched() async throws {
    let fixture = try DeckFixture()
    let store = fixture.store
    try await fixture.prepare()
    let button = try fixture.button(at: fixture.end)
    try await store.createButton(button)
    let smaller = try Deck(
        id: fixture.deck.id, profileID: fixture.profile.id, name: "Small", layout: GridLayout(rows: 1, columns: 1),
        createdAt: fixture.deck.createdAt, updatedAt: fixture.deck.updatedAt
    )
    await #expect(throws: RepositoryFailure.positionOutsideGrid) {
        try await store.updateDeck(smaller, replacing: fixture.deck)
    }
    #expect(await store.deck(id: fixture.deck.id) == fixture.deck)
    #expect(try await store.moveButton(id: button.id, to: fixture.start).position == fixture.start)
    try await store.updateDeck(smaller, replacing: fixture.deck)
    await #expect(throws: RepositoryFailure.conflict) {
        try await store.updateDeck(fixture.deck, replacing: fixture.deck)
    }
}

@Test func macroUpdatesRejectIndirectCyclesWithoutChangingStoredDefinitions() async throws {
    let store = InMemoryRepositories()
    let policy = try ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(1)))
    let first = try MacroDefinition(
        id: MacroID(), name: "First", steps: [.delay(.milliseconds(1))],
        executionPolicy: policy, failurePolicy: .stopOnFailure
    )
    let second = try MacroDefinition(
        id: MacroID(), name: "Second", steps: [.runMacro(first.id)],
        executionPolicy: policy, failurePolicy: .stopOnFailure
    )
    await #expect(throws: DomainError.missingMacro) { try await store.saveMacro(second) }
    try await store.saveMacro(first)
    try await store.saveMacro(second)
    let recursive = try MacroDefinition(
        id: first.id, name: "First", steps: [.runMacro(second.id)],
        executionPolicy: policy, failurePolicy: .stopOnFailure
    )
    await #expect(throws: DomainError.recursiveMacro) { try await store.saveMacro(recursive) }
    #expect(await store.macro(id: first.id) == first)
    await #expect(throws: RepositoryFailure.ownedRecordsExist) { try await store.deleteMacro(id: first.id) }
}
