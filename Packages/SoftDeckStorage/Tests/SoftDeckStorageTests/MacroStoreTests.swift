import Foundation
import SoftDeckModels
@testable import SoftDeckStorage
import Testing

private func storedMacro(steps: [MacroStep] = [.delay(.milliseconds(500))]) throws -> MacroDefinition {
    try MacroDefinition(id: MacroID(), name: "Workflow", steps: steps,
                        executionPolicy: ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(2))),
                        failurePolicy: .stopOnFailure)
}

@Test func macroDraftsUseOptimisticRevisionAndHistoryReopensWithoutResuming() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appending(path: "Library.store")
    let store = try await SwiftDataLibrary.open(at: url)
    let macro = try storedMacro()
    try await store.saveMacroDraft(macro, expectedRevision: nil)
    let saved = try #require(try await store.macro(id: macro.id))
    #expect(saved.metadata.revision == 1)
    await #expect(throws: RepositoryFailure.conflict) {
        try await store.saveMacroDraft(macro, expectedRevision: nil)
    }
    let run = MacroRunRecord(macroID: macro.id, revision: saved.metadata.revision)
    try await store.beginMacroRun(run)
    let restored = try await SwiftDataLibrary.open(at: url)
    #expect(try await restored.macro(id: macro.id) == saved)
    try await restored.markInterruptedMacroRuns()
    #expect(try await restored.macroHistory().first?.status == .interrupted)
}

@Test func macroDeletionRejectsDependenciesAndRepairsDeckBindings() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let macro = try storedMacro()
    let dependent = try storedMacro(steps: [.runMacro(macro.id)])
    try await store.saveMacro(macro)
    try await store.saveMacro(dependent)
    await #expect(throws: RepositoryFailure.ownedRecordsExist) { try await store.deleteMacro(id: macro.id) }
    try await store.deleteMacro(id: dependent.id)
    let time = Date()
    let profile = try Profile(id: ProfileID(), name: "Workspace", createdAt: time, updatedAt: time)
    let deck = try Deck(id: DeckID(), profileID: profile.id, name: "Root", layout: GridLayout(rows: 1, columns: 1),
                        createdAt: time, updatedAt: time)
    let button = try DeckButton(id: ButtonID(), deckID: deck.id, title: "Run",
                                position: GridPosition(row: 0, column: 0), appearance: ButtonAppearance(),
                                bindings: [macro.id.executionBinding(order: 0)])
    try await store.initializeIfNeeded(InitialLibrary(profiles: [profile], decks: [deck], buttons: [button]),
                                       appearance: .dark)
    try await store.deleteMacro(id: macro.id)
    #expect(try await store.button(id: button.id)?.bindings.isEmpty == true)
    #expect(try await store.macros().isEmpty)
}

@Test func olderLibraryArchiveDefaultsToEmptyMacroRecords() throws {
    let encoded = try JSONEncoder().encode(LibraryArchive(LocalLibraryState()))
    var archive = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    archive["macros"] = nil
    let data = try JSONSerialization.data(withJSONObject: archive)
    let restored = try JSONDecoder().decode(LibraryArchive.self, from: data).restored()
    #expect(restored.macros.definitions.isEmpty)
    #expect(restored.macros.history.isEmpty)
}
