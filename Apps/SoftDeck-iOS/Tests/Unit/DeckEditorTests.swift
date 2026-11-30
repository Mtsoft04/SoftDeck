import Foundation
@testable import SoftDeck
import SoftDeckModels
import SoftDeckStorage
import Testing

private func deckFixture(rows: Int = 3, columns: Int = 3) throws -> DeckDocument {
    let date = Date(timeIntervalSince1970: 10)
    let deck = try Deck(id: DeckID(), profileID: ProfileID(), name: "Editor",
                        layout: GridLayout(rows: rows, columns: columns), createdAt: date, updatedAt: date)
    let first = try DeckButton(id: ButtonID(), deckID: deck.id, title: "First",
                               position: GridPosition(row: 0, column: 0), appearance: ButtonAppearance())
    let second = try DeckButton(id: ButtonID(), deckID: deck.id, title: "Second",
                                position: GridPosition(row: 1, column: 1), appearance: ButtonAppearance())
    return try DeckDocument(deck: deck, buttons: [first, second])
}

@MainActor @Test func gridShrinkLeavesDraftIntactAndSwapIsUndoable() throws {
    let initial = try deckFixture()
    let editor = DeckEditorModel(document: initial)
    #expect(!editor.updateGrid(name: "Smaller", rows: 1, columns: 1))
    #expect(editor.document == initial)
    #expect(editor.undoHistory.isEmpty)
    let first = try #require(initial.buttons.first)
    let second = try #require(initial.buttons.last)
    #expect(editor.move(first.id, to: second.position))
    #expect(editor.document.buttons.first?.id == second.id)
    editor.undo()
    #expect(editor.document == initial)
    editor.redo()
    #expect(editor.document.buttons.first?.id == second.id)
}

@MainActor @Test func duplicateAndBulkChangesHaveNewIdentifiersAndBoundedHistory() throws {
    let initial = try deckFixture()
    let editor = DeckEditorModel(document: initial)
    let first = try #require(initial.buttons.first)
    editor.duplicate(first)
    #expect(Set(editor.document.buttons.map(\.id)).count == 3)
    editor.toggleSelection()
    editor.select(first.id)
    editor.setEnabled(false)
    #expect(editor.document.buttons.first(where: { $0.id == first.id })?.isEnabled == false)
    #expect(editor.document.buttons.filter { $0.isEnabled }.count == 2)
    for index in 0 ..< 25 {
        #expect(editor.updateGrid(name: "Deck \(index)", rows: 3, columns: 3))
    }
    #expect(editor.undoHistory.count == 20)
    editor.togglePreview()
    #expect(editor.selected.isEmpty)
    #expect(!editor.multiple)
}

@MainActor @Test func draftsRecoverMatchingBaseAndRejectObsoleteWrites() async throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: path) }
    let initial = try deckFixture()
    let editor = DeckEditorModel(document: initial)
    let drafts = DeckDrafts(directory: path)
    #expect(editor.updateGrid(name: "Draft 1", rows: 3, columns: 3))
    let older = editor.document
    #expect(editor.updateGrid(name: "Draft 2", rows: 4, columns: 4))
    let latest = editor.document
    try await drafts.save(latest, replacing: initial, revision: 2)
    try await drafts.save(older, replacing: initial, revision: 1)
    #expect(try await drafts.load(for: initial) == latest)
    await #expect(throws: RepositoryFailure.conflict) { try await drafts.load(for: older) }
    try await drafts.finish(initial.deck.id)
    try await drafts.save(latest, replacing: initial, revision: 3)
    #expect(try await drafts.load(for: initial) == nil)
}

@MainActor @Test func savedControlPathRefusesTileActivationWhileEditorIsOpen() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let document = try deckFixture()
    let model = LibraryModel(store: store, dependencies: .local(library: store))
    let button = try #require(document.buttons.first)
    model.suspendControl(for: document.deck.id)
    await model.tapTile(button)
    #expect(model.notice == nil)
    model.resumeControl(for: document.deck.id)
    await model.tapTile(button)
    #expect(model.notice == .disconnected)
}

@MainActor @Test func measuresInMemoryGridSwapForReferenceDeckSizes() throws {
    let clock = ContinuousClock()
    for (rows, columns) in [(3, 5), (4, 8), (8, 8)] {
        let fixture = try deckFixture(rows: rows, columns: columns)
        let deck = fixture.deck
        let buttons = try (0 ..< (rows * columns)).map { index in
            try DeckButton(id: ButtonID(), deckID: deck.id, title: "Button \(index)",
                           position: GridPosition(row: index / columns, column: index % columns),
                           appearance: ButtonAppearance())
        }
        let editor = try DeckEditorModel(document: DeckDocument(deck: deck, buttons: buttons))
        let first = try #require(buttons.first)
        let last = try #require(buttons.last)
        let start = clock.now
        for _ in 0 ..< 100 {
            #expect(editor.move(first.id, to: last.position))
            #expect(editor.move(first.id, to: first.position))
        }
        print("Deck editor mutation benchmark: \(buttons.count) buttons, 200 swaps, \(start.duration(to: clock.now))")
        #expect(editor.document.buttons == buttons)
    }
}
