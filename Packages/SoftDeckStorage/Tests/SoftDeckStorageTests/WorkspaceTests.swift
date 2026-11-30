import Foundation
import SoftDeckModels
@testable import SoftDeckStorage
import Testing

private struct WorkspaceFixture {
    let store: SwiftDataLibrary
    let profile: Profile
    let root: Deck
}

private func workspaceFixture() async throws -> WorkspaceFixture {
    let library = try await SwiftDataLibrary.open(inMemory: true)
    let time = Date(timeIntervalSince1970: 42)
    let profile = try Profile(id: ProfileID(), name: "Studio", createdAt: time, updatedAt: time)
    let deck = try Deck(id: DeckID(), profileID: profile.id, name: "Root", layout: GridLayout(rows: 2, columns: 2),
                        createdAt: time, updatedAt: time)
    try await library.initializeIfNeeded(InitialLibrary(profiles: [profile], decks: [deck], buttons: []),
                                         appearance: .dark)
    return WorkspaceFixture(store: library, profile: profile, root: deck)
}

@Test func folderCyclesAndDepthAreAtomic() async throws {
    let fixture = try await workspaceFixture()
    let store = fixture.store
    let profile = fixture.profile
    let first = try await store.createFolder(profile: profile.id, parent: nil, name: "First")
    let second = try await store.createFolder(profile: profile.id, parent: first.id, name: "Second")
    await #expect(throws: WorkspaceError.invalidHierarchy) {
        try await store.updateFolder(id: first.id, name: "Renamed", parent: second.id)
    }
    #expect(try await store.deck(id: first.deckID)?.name == "First")
    var deepest = second
    for depth in 3 ... 8 {
        deepest = try await store.createFolder(profile: profile.id, parent: deepest.id, name: "Level \(depth)")
    }
    let deepestID = deepest.id
    await #expect(throws: WorkspaceError.invalidHierarchy) {
        _ = try await store.createFolder(profile: profile.id, parent: deepestID, name: "Too deep")
    }
    #expect(try await store.decks(profileID: profile.id).count == 9)
}

@Test func folderDeletionMovesChildrenAndRemovesReferences() async throws {
    let fixture = try await workspaceFixture()
    let store = fixture.store
    let profile = fixture.profile
    let root = fixture.root
    let parent = try await store.createFolder(profile: profile.id, parent: nil, name: "Parent")
    let child = try await store.createFolder(profile: profile.id, parent: parent.id, name: "Child")
    let button = try DeckButton(id: ButtonID(), deckID: root.id, title: "Open Parent",
                                position: GridPosition(row: 0, column: 0), appearance: ButtonAppearance(),
                                bindings: [LocalNavigation.folder(parent.id).binding(order: 0)])
    try await store.createButton(button)
    try await store.activate(profile: profile.id, deck: parent.deckID)
    try await store.deleteFolder(id: parent.id, subtree: false)
    let tree = try await store.profileDocument(id: profile.id)
    #expect(tree.folders.map(\.id) == [child.id])
    #expect(tree.folders.first?.parentID == nil)
    #expect(try await store.button(id: button.id)?.bindings.isEmpty == true)
    #expect(try await store.settings().activeDeckID == nil)
}

@Test func portableCopyRemapsNavigationAndDropsApplicationSettings() async throws {
    let fixture = try await workspaceFixture()
    let store = fixture.store
    let profile = fixture.profile
    let root = fixture.root
    let folder = try await store.createFolder(profile: profile.id, parent: nil, name: "Folder")
    let button = try DeckButton(id: ButtonID(), deckID: root.id, title: "Open",
                                position: GridPosition(row: 0, column: 0), appearance: ButtonAppearance(),
                                bindings: [LocalNavigation.folder(folder.id).binding(order: 0)])
    try await store.createButton(button)
    try await store.updateWorkspace {
        $0.profiles[profile.id, default: .init()].favorite = true
        $0.profiles[profile.id, default: .init()].rootDeck = root.id
    }
    let original = try await store.profileDocument(id: profile.id)
    let copy = try ProfileDocument.decodePortable(original.encodePortable(allowing: []), allowing: [])
    let id = try await store.createProfileCopy(copy, name: "Imported")
    let imported = try await store.profileDocument(id: id)
    let newFolder = try #require(imported.folders.first)
    let binding = try #require(imported.decks.flatMap(\.buttons).first?.bindings.first)
    #expect(newFolder.id != folder.id)
    #expect(binding.id != button.bindings.first?.id)
    #expect(LocalNavigation(binding: binding) == .folder(newFolder.id))
    #expect(imported.preferences.rootDeck != root.id)
    #expect(!imported.preferences.favorite)
    #expect(try await store.settings().activeProfileID == nil)
}

@Test func profileActivationLocksAndPersistsHistory() async throws {
    let fixture = try await workspaceFixture()
    let store = fixture.store
    let profile = fixture.profile
    let root = fixture.root
    try await store.activate(profile: profile.id, deck: root.id, lock: true)
    try await store.activate(profile: profile.id, deck: root.id)
    let preferences = try await store.workspace()
    #expect(preferences.recent == [profile.id])
    #expect(preferences.profiles[profile.id]?.lastDeck == root.id)
    #expect(preferences.locked)
    try await store.deleteProfileAndContents(id: profile.id)
    #expect(try await store.workspace().recent.isEmpty)
}

@Test func switchingPrefersDeviceRuleAndRespectsManualLock() {
    let agent = DeviceID()
    let general = ProfileID()
    let scoped = ProfileID()
    let bundle = "com.apple.finder"
    var prefs = WorkspacePreferences()
    prefs.automaticSwitching = true
    prefs.rules = [
        .init(bundleIdentifier: bundle, profileID: general, priority: 10),
        .init(bundleIdentifier: bundle, profileID: scoped, deviceID: agent),
        .init(bundleIdentifier: bundle, profileID: scoped, priority: Int.min),
    ]
    #expect(prefs.preferredProfile(device: agent, bundleID: bundle)?.0 == scoped)
    #expect(prefs.preferredProfile(device: DeviceID(), bundleID: bundle)?.0 == general)
    #expect(prefs.preferredProfile(device: agent, bundleID: "COM.APPLE.FINDER") == nil)
    prefs.locked = true
    #expect(prefs.preferredProfile(device: agent, bundleID: bundle) == nil)
}

@Test func copyingFolderKeepsChildrenAndMovingADeckRejectsInboundLinks() async throws {
    let fixture = try await workspaceFixture()
    let store = fixture.store
    let profile = fixture.profile
    let parent = try await store.createFolder(profile: profile.id, parent: nil, name: "Parent")
    _ = try await store.createFolder(profile: profile.id, parent: parent.id, name: "Child")
    try await store.duplicateFolder(parent.id, name: "Copy")
    let folders = try await store.profileDocument(id: profile.id).folders
    let top = try #require(folders.first { $0.name == "Copy" })
    #expect(folders.filter { $0.parentID == top.id }.count == 1)
    let newProfile = try Profile(id: ProfileID(), name: "Another",
                                 createdAt: profile.createdAt, updatedAt: profile.updatedAt)
    try await store.createProfile(newProfile)
    let link = try DeckButton(id: ButtonID(), deckID: parent.deckID, title: "Root",
                              position: GridPosition(row: 0, column: 0), appearance: ButtonAppearance(),
                              bindings: [LocalNavigation.deck(fixture.root.id).binding(order: 0)])
    try await store.createButton(link)
    await #expect(throws: WorkspaceError.deckInUse) {
        try await store.moveWorkspaceDeck(fixture.root.id, to: newProfile.id)
    }
    try await store.deleteButton(id: link.id)
    try await store.moveWorkspaceDeck(fixture.root.id, to: newProfile.id)
    #expect(try await store.deck(id: fixture.root.id)?.profileID == newProfile.id)
}

@Test func folderAndWorkspacePreferencesReopenFromDisk() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "Library.store")
    let store = try await SwiftDataLibrary.open(at: url)
    let now = Date(timeIntervalSince1970: 4)
    let profile = try Profile(id: ProfileID(), name: "History", createdAt: now, updatedAt: now)
    try await store.createProfile(profile)
    let node = try await store.createFolder(profile: profile.id, parent: nil, name: "Reports")
    try await store.updateWorkspace { $0.profiles[profile.id, default: .init()].favorite = true }
    try await store.activate(profile: profile.id, deck: node.deckID, lock: true)
    let reopened = try await SwiftDataLibrary.open(at: url)
    #expect(try await reopened.profileDocument(id: profile.id).folders == [node])
    #expect(try await reopened.workspace().profiles[profile.id]?.favorite == true)
    #expect(try await reopened.workspace().locked)
    #expect(try await reopened.settings().activeDeckID == node.deckID)
}

@Test func phaseNineArchiveWithoutWorkspaceRetainsIdentifiers() throws {
    let time = Date(timeIntervalSince1970: 42)
    let profile = try Profile(id: ProfileID(), name: "Previous profile", createdAt: time, updatedAt: time)
    let deck = try Deck(id: DeckID(), profileID: profile.id, name: "Previous deck",
                        layout: GridLayout(rows: 1, columns: 1), createdAt: time, updatedAt: time)
    var state = LocalLibraryState()
    try state.records.createProfile(profile)
    try state.records.createDeck(deck)
    state.preferences.activeProfileID = profile.id
    state.preferences.activeDeckID = deck.id
    let bytes = try JSONEncoder().encode(LibraryArchive(state))
    var object = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    object.removeValue(forKey: "workspace")
    let previous = try JSONSerialization.data(withJSONObject: object)
    let restored = try JSONDecoder().decode(LibraryArchive.self, from: previous).restored()
    #expect(restored.workspace.folders.isEmpty)
    #expect(restored.workspace.preferences == WorkspacePreferences())
    #expect(restored.records.profile(id: profile.id) == profile)
    #expect(restored.records.deck(id: deck.id) == deck)
    #expect(restored.preferences.activeDeckID == deck.id)
}

@Test func measuresReadingPopulatedWorkspaceSummaries() async throws {
    let fixture = try await workspaceFixture()
    for index in 0 ..< 16 {
        _ = try await fixture.store.createFolder(profile: fixture.profile.id, parent: nil, name: "Folder \(index)")
    }
    let clock = ContinuousClock()
    let start = clock.now
    for _ in 0 ..< 100 {
        let result = try await fixture.store.profileLibrary()
        #expect(result.first?.folders.count == 16)
        #expect(result.first?.decks.count == 17)
    }
    print("Workspace summary benchmark: 100 reads of 17 decks, \(start.duration(to: clock.now))")
}
