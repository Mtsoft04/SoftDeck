import Foundation
import ImageIO
import SoftDeckModels
import SoftDeckStorage
import Testing

private struct LocalFixture {
    let profile: Profile
    let deck: Deck
    let button: DeckButton

    init() throws {
        let date = Date(timeIntervalSince1970: 10)
        profile = try Profile(id: ProfileID(), name: "Studio", createdAt: date, updatedAt: date)
        deck = try Deck(id: DeckID(), profileID: profile.id, name: "Studio",
                        layout: GridLayout(rows: 2, columns: 2), createdAt: date, updatedAt: date)
        let type = try #require(ActionTypeID(rawValue: "softdeck.actions.keyboardshortcut"))
        let configuration = try ActionConfiguration(["count": .integer(5)])
        let binding = try ActionBinding(
            id: ActionBindingID(), typeID: type, trigger: .press, configuration: configuration,
            executionOrder: 0, isEnabled: false
        )
        button = try DeckButton(
            id: ButtonID(), deckID: deck.id, title: "Play", position: GridPosition(row: 0, column: 0),
            appearance: ButtonAppearance(icon: IconReference(rawValue: "play.fill"), tint: 0x112233),
            bindings: [binding]
        )
    }

    var seed: InitialLibrary {
        InitialLibrary(profiles: [profile], decks: [deck], buttons: [button])
    }
}

@Test func diskLibraryReopensWithBindingAndSettings() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("Library.store")
    let fixture = try LocalFixture()

    let first = try await SwiftDataLibrary.open(at: url)
    try await first.initializeIfNeeded(fixture.seed, appearance: .oled)
    var settings = try await first.settings()
    settings.onboardingCompleted = true
    settings.activeProfileID = fixture.profile.id
    settings.activeDeckID = fixture.deck.id
    try await first.saveSettings(settings)

    let reopened = try await SwiftDataLibrary.open(at: url)
    #expect(try await reopened.profile(id: fixture.profile.id) == fixture.profile)
    #expect(try await reopened.deck(id: fixture.deck.id) == fixture.deck)
    #expect(try await reopened.button(id: fixture.button.id) == fixture.button)
    #expect(try await reopened.settings() == settings)
}

@Test func confirmedDeleteRemovesOnlyOwnedContentAndNeverReseeds() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let first = try LocalFixture()
    let second = try LocalFixture()
    try await store.initializeIfNeeded(first.seed, appearance: .dark)
    try await store.createProfile(second.profile)
    try await store.createDeck(second.deck)
    try await store.createButton(second.button)
    await #expect(throws: RepositoryFailure.ownedRecordsExist) { try await store.deleteProfile(id: first.profile.id) }

    var settings = try await store.settings()
    settings.activeProfileID = first.profile.id
    settings.activeDeckID = first.deck.id
    try await store.saveSettings(settings)
    try await store.deleteProfileAndContents(id: first.profile.id)
    try await store.initializeIfNeeded(first.seed, appearance: .light)
    #expect(try await store.profiles() == [second.profile])
    #expect(try await store.button(id: first.button.id) == nil)
    #expect(try await store.button(id: second.button.id) == second.button)
    #expect(try await store.settings().activeProfileID == nil)
    #expect(try await store.settings().appearance == .dark)
}

@Test func failedSeedLeavesStoreUninitializedAndRetryable() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let fixture = try LocalFixture()
    let invalid = InitialLibrary(profiles: [fixture.profile], decks: [], buttons: [fixture.button])
    await #expect(throws: RepositoryFailure.invalidOwner) {
        try await store.initializeIfNeeded(invalid, appearance: .dark)
    }
    #expect(try await store.profiles().isEmpty)
    #expect(try await !store.isInitialized())
    try await store.initializeIfNeeded(fixture.seed, appearance: .light)
    #expect(try await store.isInitialized())
}

@Test func preferenceValidationRejectsBrokenGridValues() {
    #expect(throws: DomainError.invalidGrid) {
        try DeckPreferences(columns: 0, spacing: 12, radius: 16, showTitles: true, keepAwake: false, animations: true)
    }
    #expect(throws: DomainError.invalidGrid) {
        try DeckPreferences(columns: 3, spacing: 100, radius: 16, showTitles: true, keepAwake: false, animations: true)
    }
    let json = #"{"columns":3,"spacing":12,"radius":99,"showTitles":true,"keepAwake":false,"animations":true}"#
    let broken = Data(json.utf8)
    #expect(throws: DomainError.invalidGrid) {
        try JSONDecoder().decode(DeckPreferences.self, from: broken)
    }
}

@Test func invalidLocalStoreIsNotSilentlyReplaced() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".store")
    defer { try? FileManager.default.removeItem(at: url) }
    let original = Data("unrecognized local store".utf8)
    try original.write(to: url)
    await #expect(throws: LocalLibraryError.unavailable) { try await SwiftDataLibrary.open(at: url) }
    #expect(try Data(contentsOf: url) == original)
}

@Test func editorTransactionSwapsAndRejectsStaleSnapshot() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let fixture = try LocalFixture()
    try await store.initializeIfNeeded(fixture.seed, appearance: .dark)
    let other = try DeckButton(id: ButtonID(), deckID: fixture.deck.id, title: "Next",
                               position: GridPosition(row: 0, column: 1), appearance: ButtonAppearance())
    try await store.createButton(other)
    let original = try await store.deckDocument(id: fixture.deck.id)
    let swapped = try DeckDocument(deck: fixture.deck, buttons: [
        fixture.button.moved(to: other.position), other.moved(to: fixture.button.position),
    ])
    try await store.saveDeckDocument(swapped, replacing: original)
    #expect(try await store.deckDocument(id: fixture.deck.id) == swapped)
    await #expect(throws: RepositoryFailure.conflict) {
        try await store.saveDeckDocument(original, replacing: original)
    }
    #expect(try await store.deckDocument(id: fixture.deck.id) == swapped)
}

@Test func editorDocumentRejectsInvalidCellsAndMissingAsset() throws {
    let fixture = try LocalFixture()
    let samePosition = try DeckButton(id: ButtonID(), deckID: fixture.deck.id, title: "Other",
                                      position: fixture.button.position, appearance: ButtonAppearance())
    #expect(throws: DeckDocumentError.invalidLayout) {
        try DeckDocument(deck: fixture.deck, buttons: [fixture.button, samePosition])
    }
    let missingImage = try DeckButton(id: ButtonID(), deckID: fixture.deck.id, title: "Image",
                                      position: fixture.button.position,
                                      appearance: ButtonAppearance(icon: IconReference(rawValue: "asset.missing")))
    #expect(throws: DeckDocumentError.invalidAsset) {
        try DeckDocument(deck: fixture.deck, buttons: [missingImage])
    }
    let invalid = try DeckDocument(deck: fixture.deck, buttons: [missingImage],
                                   images: ["asset.missing": Data([0x01])])
    let wire = try invalid.encoded()
    #expect(throws: DeckDocumentError.invalidAsset) { try DeckDocument.decode(wire) }
}

@Test func editorInterchangeRedactsParametersAndRejectsMalformedInput() throws {
    let fixture = try LocalFixture()
    let snapshot = try DeckDocument(deck: fixture.deck, buttons: [fixture.button])
    #expect(try DeckDocument.decode(snapshot.encoded()) == snapshot)
    let export = try snapshot.exported(allowing: [])
    let imported = try DeckDocument.importing(export, allowing: [])
    let binding = try #require(imported.buttons.first?.bindings.first)
    #expect(binding.configuration.values.isEmpty)
    #expect(!binding.isEnabled)
    let json = try #require(String(bytes: export, encoding: .utf8))
    #expect(!json.contains("\"count\""))
    let hostile = try DeckDocument.importing(snapshot.encoded(), allowing: [])
    #expect(hostile == imported)
    let version = json.replacingOccurrences(of: "\"format\":1", with: "\"format\":9")
    #expect(throws: DeckDocumentError.unsupportedVersion) { try DeckDocument.decode(Data(version.utf8)) }
    #expect(throws: DeckDocumentError.exceedsLimit) {
        try DeckDocument.decode(Data(repeating: 0, count: DeckDocument.byteLimit + 1))
    }
}

@Test func editorImagesPersistAndAreRemovedAfterLastReference() async throws {
    let fixture = try LocalFixture()
    let context = try #require(CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                                         space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    let image = try #require(context.makeImage())
    let bytes = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    try #require(CGImageDestinationFinalize(destination))
    let raw = bytes as Data
    let icon = try #require(IconReference(rawValue: "asset.small-image"))
    let button = try DeckButton(id: fixture.button.id, deckID: fixture.deck.id, title: fixture.button.title,
                                position: fixture.button.position, appearance: ButtonAppearance(icon: icon))
    let document = try DeckDocument(deck: fixture.deck, buttons: [button], images: [icon.rawValue: raw])
    let imported = try DeckDocument.importing(document.exported(allowing: []), allowing: [])
    let importedIcon = try #require(imported.buttons.first?.appearance.icon)
    #expect(importedIcon != icon)
    #expect(imported.images.count == 1)
    #expect(imported.images[importedIcon.rawValue] != nil)

    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Library.store")
    let store = try await SwiftDataLibrary.open(at: url)
    try await store.initializeIfNeeded(fixture.seed, appearance: .dark)
    let saved = try await store.deckDocument(id: fixture.deck.id)
    try await store.saveDeckDocument(document, replacing: saved)

    let reopened = try await SwiftDataLibrary.open(at: url)
    #expect(try await reopened.deckDocument(id: fixture.deck.id) == document)
    try await reopened.saveDeckDocument(saved, replacing: document)
    #expect(try await reopened.deckDocument(id: fixture.deck.id).images.isEmpty)
}
