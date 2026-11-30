import Foundation
import SoftDeckModels
@testable import SoftDeckStorage
import Testing

private func starter(_ store: SwiftDataLibrary) async throws -> Deck {
    let profile = try await store.saveWorkspaceProfile(previous: nil, name: "Studio", description: nil, appearance: nil)
    let time = Date(timeIntervalSince1970: 5)
    let deck = try Deck(id: DeckID(), profileID: profile.id, name: "Live", layout: GridLayout(rows: 2, columns: 2),
                        createdAt: time, updatedAt: time)
    try await store.createDeck(deck)
    return deck
}

@Test func studioCommitsAtomicallyAndRejectsAStaleRevision() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let deck = try await starter(store)
    let original = try await store.studioDeck(deck.id)
    let position = try GridPosition(row: 0, column: 0)
    let button = try DeckButton(id: ButtonID(), deckID: deck.id, title: "Note", position: position, appearance: .init())
    let proposed = try DeckDocument(deck: deck, buttons: [button])
    let revision = try await store.commitStudioDeck(proposed, replacing: original)
    #expect(revision.sequence == 1)
    #expect(try await store.studioHistory(deck.id).first?.difference.added == 1)
    await #expect(throws: RepositoryFailure.conflict) {
        try await store.commitStudioDeck(original.document, replacing: original)
    }
    #expect(try await store.studioDeck(deck.id) == revision)
    let noop = try await store.commitStudioDeck(proposed, replacing: revision)
    #expect(noop.sequence == 1)
}

@Test func studioRevisionsPersistAndPortableFilesStripBindings() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try await SwiftDataLibrary.open(at: root.appending(path: "Studio.store"))
    let deck = try await starter(store)
    let original = try await store.studioDeck(deck.id)
    let binding = try ActionBinding(
        id: ActionBindingID(), typeID: #require(ActionTypeID(rawValue: "softdeck.studio.fixture")),
        trigger: .press, configuration: ActionConfiguration(["entry": .string("fixture-only")]),
        executionOrder: 0, isEnabled: true
    )
    let position = try GridPosition(row: 0, column: 0)
    let button = try DeckButton(id: ButtonID(), deckID: deck.id, title: "Action", position: position,
                                appearance: ButtonAppearance(), bindings: [binding])
    let document = try DeckDocument(deck: deck, buttons: [button])
    _ = try await store.commitStudioDeck(document, replacing: original)
    let fresh = try await SwiftDataLibrary.open(at: root.appending(path: "Studio.store"))
    #expect(try await fresh.studioDeck(deck.id).sequence == 1)
    let exported = try document.exported(allowing: [])
    #expect(try #require(String(bytes: exported, encoding: .utf8)).contains("fixture-only") == false)
    let restored = try DeckDocument.importing(exported, allowing: [])
    #expect(restored.buttons.first?.bindings.first?.isEnabled == false)
    #expect(restored.buttons.first?.bindings.first?.configuration.values.isEmpty == true)
}

@Test func earlierArchiveHasAnEmptyStudioLedger() throws {
    let bytes = try JSONEncoder().encode(LibraryArchive(LocalLibraryState()))
    var fields = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    fields["studio"] = nil
    let decoded = try JSONDecoder().decode(LibraryArchive.self, from: JSONSerialization.data(withJSONObject: fields))
    #expect(try decoded.restored().studio.entries.isEmpty)
}

@Test func studioMeasuresStableDiffForLargeDecks() async throws {
    let library = try await SwiftDataLibrary.open(inMemory: true)
    let starter = try await starter(library)
    let layout = try GridLayout(rows: 32, columns: 32)
    let deck = try Deck(id: starter.id, profileID: starter.profileID, name: starter.name, layout: layout,
                        createdAt: starter.createdAt, updatedAt: starter.updatedAt)
    let buttons = try (0 ..< 1024).map { index in
        try DeckButton(id: ButtonID(), deckID: deck.id, title: "Cell \(index)",
                       position: GridPosition(row: index / 32, column: index % 32), appearance: ButtonAppearance())
    }
    let before = try DeckDocument(deck: deck, buttons: buttons)
    let after = try DeckDocument(deck: deck, buttons: Array(buttons.dropLast()))
    let clock = ContinuousClock()
    let start = clock.now
    for _ in 0 ..< 100 {
        #expect(StudioDeckDifference(from: before, to: after).removed == 1)
    }
    print("Studio benchmark: 100 diffs of a 1024-cell deck, \(start.duration(to: clock.now))")
}

@Test func studioConflictedDraftCanOnlyBeRecoveredAsAnOwnedCopy() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let library = try await SwiftDataLibrary.open(inMemory: true)
    let deck = try await starter(library)
    let base = try await library.deckDocument(id: deck.id)
    let position = try GridPosition(row: 0, column: 0)
    let note = try DeckButton(id: ButtonID(), deckID: deck.id, title: "Draft", position: position, appearance: .init())
    let draft = try DeckDocument(deck: deck, buttons: [note])
    let journal = DeckDrafts(directory: root)
    try await journal.save(draft, replacing: base, revision: 1)
    let other = try DeckButton(id: ButtonID(), deckID: deck.id, title: "Saved", position: position, appearance: .init())
    let changed = try DeckDocument(deck: deck, buttons: [other])
    await #expect(throws: RepositoryFailure.conflict) { try await journal.load(for: changed) }
    #expect(try await journal.loadForCopy(of: deck) == draft)
}

@Test func studioFollowersPreserveIdentityAndLocalConflictsAcrossReopen() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let path = root.appending(path: "Followed.store")
    let store = try await SwiftDataLibrary.open(at: path)
    let destination = try await starter(store)
    let published = try Deck(id: DeckID(), profileID: ProfileID(), name: "Published",
                             layout: GridLayout(rows: 1, columns: 2), createdAt: Date(), updatedAt: Date())
    let id = ButtonID()
    let agent = DeviceID()
    func snapshot(_ title: String, column: Int) throws -> DeckDocument {
        let button = try DeckButton(id: id, deckID: published.id, title: title,
                                    position: GridPosition(row: 0, column: column), appearance: .init())
        return try DeckDocument(deck: published, buttons: [button])
    }
    let initial = try snapshot("First", column: 0)
    #expect(try await store.applyStudioPublication(initial, revision: 1, agent: agent, followIn: destination.profileID))
    let local = try #require(try await store.settings().activeDeckID)
    let first = try await store.deckDocument(id: local)
    let fresh = try await SwiftDataLibrary.open(at: path)
    #expect(try await fresh.hasStudioFollow(from: agent))
    let second = try snapshot("Second", column: 1)
    #expect(try await fresh.applyStudioPublication(second, revision: 2, agent: DeviceID()) == false)
    #expect(try await fresh.applyStudioPublication(second, revision: 2, agent: agent))
    let updated = try await fresh.deckDocument(id: local)
    #expect(updated.buttons.first?.id == first.buttons.first?.id)
    #expect(updated.buttons.first?.title == "Second")
    #expect(try await fresh.applyStudioPublication(initial, revision: 1, agent: agent) == false)
    let changed = try DeckDocument(deck: updated.deck, buttons: [])
    try await fresh.saveDeckDocument(changed, replacing: updated)
    await #expect(throws: RepositoryFailure.conflict) {
        try await fresh.applyStudioPublication(initial, revision: 3, agent: agent)
    }
    #expect(try await fresh.deckDocument(id: local) == changed)
    try await fresh.stopStudioFollow(local)
    #expect(try await fresh.hasStudioFollow(from: agent) == false)
}
