import Foundation
import SoftDeckModels
import SoftDeckStorage

extension LibraryModel {
    func rootDeck(for entry: ProfileSummary?, using preferences: WorkspacePreferences? = nil) -> Deck? {
        guard let entry else { return nil }
        let configured = (preferences ?? workspace).profiles[entry.id]?.rootDeck
        let nested = Set(entry.folders.map(\.deckID))
        return entry.decks.first(where: { $0.id == configured })
            ?? entry.decks.first(where: { !nested.contains($0.id) })
    }

    func select(profile id: ProfileID?) async {
        guard let id, editingDeck == nil else { return }
        if workspace.automaticSwitching, !workspace.locked {
            await updateWorkspace { $0.locked = true }
        }
        await activate(id, deck: nil, remembering: true)
    }

    func select(deck id: DeckID) async {
        guard let profile = settings.activeProfileID, editingDeck == nil else { return }
        await activate(profile, deck: id, remembering: false)
    }

    private func activate(
        _ id: ProfileID, deck: DeckID?, remembering: Bool, recordHistory: Bool = true, lock: Bool = false
    ) async {
        guard let profile = profiles.first(where: { $0.id == id }) else { return }
        let prefs = workspace.profiles[id]
        let chosen = deck ?? (remembering ? prefs?.lastDeck : nil) ?? prefs?.defaultDeck ?? rootDeck(for: profile)?.id
        guard settings.activeProfileID != id || settings.activeDeckID != chosen else { return }
        let previousProfile = settings.activeProfileID
        let previousDeck = settings.activeDeckID
        let succeeded = await run {
            try await store.activate(profile: id, deck: chosen, lock: lock)
            try await reload()
        }
        guard succeeded, recordHistory else { return }
        if previousProfile != id {
            backStack.removeAll()
        }
        if previousProfile == id, let previousDeck {
            backStack.append(previousDeck)
            backStack = Array(backStack.suffix(16))
        }
    }

    var currentProfile: ProfileSummary? {
        profiles.first { $0.id == settings.activeProfileID }
    }

    var breadcrumbs: [Folder] {
        let folders = currentProfile?.folders ?? []
        var current = folders.first { $0.deckID == settings.activeDeckID }
        var path: [Folder] = []
        while let node = current, path.count < 8 {
            path.append(node)
            current = folders.first { $0.id == node.parentID }
        }
        return path.reversed()
    }

    func navigate(_ action: LocalNavigation) async {
        guard editingDeck == nil, !busy, let profile = currentProfile else { return }
        switch action {
        case let .folder(id):
            if let folder = profile.folders.first(where: { $0.id == id }) {
                await select(deck: folder.deckID)
            }
        case let .deck(id): await select(deck: id)
        case let .profile(id): await select(profile: id)
        case .home:
            if let deck = rootDeck(for: profile) {
                await select(deck: deck.id)
            }
        case .back: await navigateBack(in: profile)
        }
    }

    private func navigateBack(in profile: ProfileSummary) async {
        let existing = Set(profile.decks.map(\.id))
        while let previous = backStack.popLast() {
            guard existing.contains(previous), previous != settings.activeDeckID else { continue }
            await activate(profile.id, deck: previous, remembering: false, recordHistory: false)
            return
        }
        let parent = breadcrumbs.dropLast().last?.deckID ?? rootDeck(for: profile)?.id
        if let parent {
            await activate(profile.id, deck: parent, remembering: false, recordHistory: false)
        }
    }

    func automaticSwitch(fullscreen: Bool) async {
        guard editingDeck == nil, !busy, !fullscreen || !workspace.protectFullscreen,
              case let .connected(session) = control.connectionState, session.deviceID == control.selected
        else { return }
        let bundleID = control.activeApplication
        guard let match = workspace.preferredProfile(device: session.deviceID, bundleID: bundleID) else { return }
        await activate(match.0, deck: match.1, remembering: false)
    }

    func updateWorkspace(_ update: @escaping @Sendable (inout WorkspacePreferences) -> Void) async {
        _ = await run {
            try await store.updateWorkspace(update)
            try await reload()
        }
    }

    func createFolder(profile: ProfileID, parent: FolderID?, name: String) async -> Bool {
        await run {
            _ = try await store.createFolder(profile: profile, parent: parent, name: name)
            try await reload()
        }
    }

    func updateFolder(_ folder: Folder, parent: FolderID?, name: String) async -> Bool {
        await run {
            try await store.updateFolder(id: folder.id, name: name, parent: parent)
            try await reload()
        }
    }

    func deleteFolder(_ id: FolderID, subtree: Bool) async {
        _ = await run {
            try await store.deleteFolder(id: id, subtree: subtree)
            try await reload()
        }
    }

    func removeDeck(_ id: DeckID) async {
        _ = await run {
            try await store.deleteWorkspaceDeck(id)
            try await reload()
        }
    }

    func profileDocument(_ id: ProfileID) async throws -> ProfileDocument {
        try await store.profileDocument(id: id)
    }

    func addProfileCopy(_ document: ProfileDocument, name: String) async {
        _ = await run {
            _ = try await store.createProfileCopy(document, name: name)
            try await reload()
        }
    }

    func duplicateProfile(_ id: ProfileID) async {
        do {
            let document = try await profileDocument(id)
            let name = String(document.profile.name.prefix(25)) + " " + localized("Copy")
            await addProfileCopy(document, name: name)
        } catch {
            problem = friendlyMessage(error)
        }
    }

    func reorderProfiles(_ order: [ProfileID]) async {
        _ = await run {
            try await store.reorderProfiles(order)
            try await reload()
        }
    }

    func moveDeck(_ deck: DeckID, to profile: ProfileID) async {
        _ = await run {
            try await store.moveWorkspaceDeck(deck, to: profile)
            try await reload()
        }
    }

    func duplicateFolder(_ folder: Folder) async {
        _ = await run {
            let name = String(folder.name.prefix(25)) + " " + localized("Copy")
            try await store.duplicateFolder(folder.id, name: name)
            try await reload()
        }
    }

    func createTemplate(_ template: ProfileTemplate) async throws {
        if let starter = template.starterName {
            let url = Bundle.main.url(forResource: "StarterProfiles", withExtension: "json")
            let library = try await StarterTemplates.load(from: url)
            if let profile = library.profiles.first(where: { $0.name == localized(starter) }) {
                let decks = try library.decks.filter { $0.profileID == profile.id }.map { deck in
                    try DeckDocument(deck: deck, buttons: library.buttons.filter { $0.deckID == deck.id })
                }
                let document = ProfileDocument(profile: profile, decks: decks, folders: [])
                await addProfileCopy(document, name: localized(template.rawValue))
                return
            }
        }
        let now = Date()
        let profile = try Profile(id: ProfileID(), name: localized(template.rawValue),
                                  createdAt: now, updatedAt: now)
        let layout = try GridLayout(rows: template == .blank ? 3 : 4, columns: 4)
        let deck = try Deck(id: DeckID(), profileID: profile.id, name: localized("My Deck"),
                            layout: layout, createdAt: now, updatedAt: now)
        let document = try ProfileDocument(profile: profile, decks: [DeckDocument(deck: deck, buttons: [])],
                                           folders: [])
        await addProfileCopy(document, name: profile.name)
    }
}

enum ProfileTemplate: String, CaseIterable, Identifiable {
    case developer = "Developer Workspace", media = "Media Studio", office = "Office Workspace"
    case creative = "Creative Studio", productivity = "Productivity Workspace", streaming = "Streaming Workspace"
    case gaming = "Gaming Workspace", blank = "Blank Workspace"
    var id: Self {
        self
    }

    var starterName: String? {
        switch self {
        case .developer: "Developer"
        case .media: "Media"
        case .office, .productivity: "Office"
        default: nil
        }
    }
}
