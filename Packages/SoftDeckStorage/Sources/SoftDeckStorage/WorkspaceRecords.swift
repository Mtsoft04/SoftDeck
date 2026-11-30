import Foundation
import SoftDeckModels

struct WorkspaceRecords: Codable, Sendable {
    var folders: [Folder] = []
    var preferences = WorkspacePreferences()

    func lineage(_ id: FolderID, index: [FolderID: Folder]? = nil) throws -> [Folder] {
        let byID = try index ?? folderIndex()
        var path: [Folder] = []
        var next: FolderID? = id
        var seen: Set<FolderID> = []
        while let current = next {
            guard path.count < 8, seen.insert(current).inserted, let folder = byID[current],
                  path.first.map({ $0.profileID == folder.profileID }) ?? true
            else { throw WorkspaceError.invalidHierarchy }
            path.append(folder)
            next = folder.parentID
        }
        return path.reversed()
    }

    private func folderIndex() throws -> [FolderID: Folder] {
        var result: [FolderID: Folder] = [:]
        for folder in folders {
            guard result.updateValue(folder, forKey: folder.id) == nil else { throw WorkspaceError.invalidHierarchy }
        }
        return result
    }

    func validate(_ records: DeckRecords) throws {
        guard folders.count <= 2048, preferences.rules.count <= 256, preferences.assignments.count <= 64,
              preferences.recent.count <= 10 else { throw WorkspaceError.limitExceeded }
        let index = try folderIndex()
        var folderDecks: Set<DeckID> = []
        for folder in folders {
            guard folder.isValidName, records.deck(id: folder.deckID)?.profileID == folder.profileID,
                  folderDecks.insert(folder.deckID).inserted else { throw WorkspaceError.invalidHierarchy }
            _ = try lineage(folder.id, index: index)
        }
        for (id, profile) in preferences.profiles {
            guard records.profile(id: id) != nil, profile.accent.map({ $0 <= 0xFFFFFF }) ?? true,
                  ![profile.rootDeck, profile.defaultDeck].compactMap(\.self).contains(where: folderDecks.contains),
                  [profile.rootDeck, profile.defaultDeck, profile.lastDeck].compactMap(\.self).allSatisfy({
                      records.deck(id: $0)?.profileID == id
                  }) else { throw WorkspaceError.invalidReference }
        }
        guard Set(preferences.recent).count == preferences.recent.count,
              preferences.recent.allSatisfy({ records.profile(id: $0) != nil }),
              preferences.defaultProfile.map({ records.profile(id: $0) != nil }) ?? true
        else { throw WorkspaceError.invalidReference }
        guard Set(preferences.rules.map(\.id)).count == preferences.rules.count,
              preferences.rules.allSatisfy({ $0.isValid && owns($0.profileID, $0.deckID, records) }),
              preferences.assignments.values.allSatisfy({ owns($0.profileID, $0.deckID, records) })
        else { throw WorkspaceError.invalidRule }
    }

    private func owns(_ profile: ProfileID, _ deck: DeckID?, _ records: DeckRecords) -> Bool {
        records.profile(id: profile) != nil && (deck.map { records.deck(id: $0)?.profileID == profile } ?? true)
    }

    mutating func removeReferences(profile: ProfileID? = nil, decks: Set<DeckID>) {
        if let profile {
            preferences.profiles[profile] = nil
            preferences.recent.removeAll { $0 == profile }
            if preferences.defaultProfile == profile {
                preferences.defaultProfile = nil
            }
        }
        preferences.rules.removeAll { $0.profileID == profile || ($0.deckID.map(decks.contains) ?? false) }
        preferences.assignments = preferences.assignments.filter {
            $0.value.profileID != profile && !($0.value.deckID.map(decks.contains) ?? false)
        }
        for id in Array(preferences.profiles.keys) {
            guard var entry = preferences.profiles[id] else { continue }
            if let deck = entry.lastDeck, decks.contains(deck) {
                entry.lastDeck = nil
            }
            if let deck = entry.defaultDeck, decks.contains(deck) {
                entry.defaultDeck = nil
            }
            if let deck = entry.rootDeck, decks.contains(deck) {
                entry.rootDeck = nil
            }
            preferences.profiles[id] = entry
        }
    }
}

public struct ProfileLibrarySummary: Sendable {
    public let profile: Profile
    public let decks: [Deck]
    public let folders: [Folder]
    public let buttons: [DeckButton]
}

public extension SwiftDataLibrary {
    func workspace() throws -> WorkspacePreferences {
        try current().workspace.preferences
    }

    func profileLibrary() throws -> [ProfileLibrarySummary] {
        let state = try current()
        let decks = Dictionary(grouping: state.records.deckRecords.values, by: \.profileID)
        let folders = Dictionary(grouping: state.workspace.folders, by: \.profileID)
        let buttons = Dictionary(grouping: state.records.buttonRecords.values, by: \.deckID)
        return state.records.profiles().map { profile in
            let owned = decks[profile.id, default: []].sorted {
                ($0.sortOrder, $0.id.rawValue) < ($1.sortOrder, $1.id.rawValue)
            }
            return ProfileLibrarySummary(profile: profile, decks: owned, folders: folders[profile.id, default: []],
                                         buttons: owned.flatMap { buttons[$0.id, default: []] })
        }
    }

    func updateWorkspace(_ edit: @Sendable (inout WorkspacePreferences) -> Void) throws {
        try commit { edit(&$0.workspace.preferences) }
    }

    func activate(profile: ProfileID, deck: DeckID?, lock: Bool = false) throws {
        try commit { state in
            guard state.records.profile(id: profile) != nil, state.workspace.preferences.profiles[profile]?.disabled
                != true else { throw WorkspaceError.invalidReference }
            if let deck, state.records.deck(id: deck)?.profileID != profile {
                throw WorkspaceError.invalidReference
            }
            if lock {
                state.workspace.preferences.locked = true
            }
            state.preferences.activeProfileID = profile
            state.preferences.activeDeckID = deck
            if let deck {
                state.workspace.preferences.profiles[profile, default: .init()].lastDeck = deck
            }
            state.workspace.preferences.recent.removeAll { $0 == profile }
            state.workspace.preferences.recent.insert(profile, at: 0)
            state.workspace.preferences.recent = Array(state.workspace.preferences.recent.prefix(10))
        }
    }

    func saveWorkspaceProfile(
        previous: Profile?, name: String, description: String?, appearance: ProfileAppearanceEdit?
    ) throws -> Profile {
        try commit { state in
            let now = Date()
            let profile = try Profile(
                id: previous?.id ?? ProfileID(), name: name, description: description ?? previous?.description ?? "",
                icon: appearance == nil ? previous?.icon : appearance?.icon, sortOrder: previous?.sortOrder ?? 0,
                createdAt: previous?.createdAt ?? now, updatedAt: max(now, previous?.updatedAt ?? now)
            )
            if let previous {
                try state.records.updateProfile(profile, replacing: previous)
            } else {
                try state.records.createProfile(profile)
            }
            if let appearance {
                state.workspace.preferences.profiles[profile.id, default: .init()].accent = appearance.accent
            }
            return profile
        }
    }

    func reorderProfiles(_ order: [ProfileID]) throws {
        try commit { state in
            guard Set(order).count == order.count, Set(order) == Set(state.records.profileRecords.keys) else {
                throw RepositoryFailure.conflict
            }
            for (index, id) in order.enumerated() {
                guard let old = state.records.profile(id: id) else { throw RepositoryFailure.notFound }
                let updated = try Profile(id: id, name: old.name, description: old.description, icon: old.icon,
                                          sortOrder: index, createdAt: old.createdAt, updatedAt: old.updatedAt)
                try state.records.updateProfile(updated, replacing: old)
            }
        }
    }

    func createFolder(profile: ProfileID, parent: FolderID?, name: String, now: Date = Date()) throws -> Folder {
        try commit { state in
            let deck = try Deck(id: DeckID(), profileID: profile, name: name, layout: GridLayout(rows: 3, columns: 4),
                                createdAt: now, updatedAt: now)
            try state.records.createDeck(deck)
            let folder = Folder(profileID: profile, parentID: parent, deckID: deck.id, name: deck.name)
            state.workspace.folders.append(folder)
            return folder
        }
    }

    func updateFolder(id: FolderID, name: String, parent: FolderID?) throws {
        try commit { state in
            guard let index = state.workspace.folders.firstIndex(where: { $0.id == id }) else {
                throw WorkspaceError.invalidReference
            }
            let folder = state.workspace.folders[index]
            guard let old = state.records.deck(id: folder.deckID) else { throw WorkspaceError.invalidReference }
            let updatedAt = max(Date(), old.updatedAt)
            let deck = try Deck(id: old.id, profileID: old.profileID, name: name, layout: old.layout,
                                sortOrder: old.sortOrder, createdAt: old.createdAt, updatedAt: updatedAt)
            try state.records.updateDeck(deck, replacing: old)
            state.workspace.folders[index].name = deck.name
            state.workspace.folders[index].parentID = parent
        }
    }

    func moveWorkspaceDeck(_ id: DeckID, to profile: ProfileID) throws {
        try commit { state in
            guard let old = state.records.deck(id: id), state.records.profile(id: profile) != nil,
                  old.profileID != profile else { throw WorkspaceError.invalidReference }
            let prefs = state.workspace.preferences
            let original = prefs.profiles[old.profileID]
            guard !state.workspace.folders.contains(where: { $0.deckID == id }),
                  !prefs.rules.contains(where: { $0.deckID == id }),
                  !prefs.assignments.values.contains(where: { $0.deckID == id }),
                  original?.rootDeck != id, original?.defaultDeck != id,
                  !state.records.buttonRecords.values.contains(where: { $0.preventsTransfer(of: id) })
            else { throw WorkspaceError.deckInUse }
            let moved = try Deck(id: id, profileID: profile, name: old.name, layout: old.layout,
                                 sortOrder: old.sortOrder, createdAt: old.createdAt,
                                 updatedAt: max(Date(), old.updatedAt))
            state.records.deckRecords[id] = moved
            if original?.lastDeck == id {
                state.workspace.preferences.profiles[old.profileID]?.lastDeck = nil
            }
            if state.preferences.activeDeckID == id {
                state.preferences.activeDeckID = nil
            }
        }
    }

    func deleteWorkspaceDeck(_ id: DeckID) throws {
        try commit { state in
            guard !state.workspace.folders.contains(where: { $0.deckID == id }) else {
                throw WorkspaceError.invalidReference
            }
            try state.removeDecks([id])
        }
    }

    func deleteFolder(id: FolderID, subtree: Bool) throws {
        try commit { state in
            guard let folder = state.workspace.folders.first(where: { $0.id == id }) else {
                throw WorkspaceError.invalidReference
            }
            let removed = try state.workspace.folders.filter {
                if $0.id == id {
                    return true
                }
                return try subtree && state.workspace.lineage($0.id).contains(where: { $0.id == id })
            }
            let removedIDs = Set(removed.map(\.id))
            state.workspace.folders.removeAll { removedIDs.contains($0.id) }
            for index in state.workspace.folders.indices where state.workspace.folders[index].parentID == id {
                state.workspace.folders[index].parentID = folder.parentID
            }
            try state.removeDecks(Set(removed.map(\.deckID)), folders: removedIDs)
        }
    }
}

extension LocalLibraryState {
    mutating func removeDecks(_ ids: Set<DeckID>, folders: Set<FolderID> = [], profile: ProfileID? = nil) throws {
        for button in records.buttonRecords.values where ids.contains(button.deckID) {
            try records.deleteButton(id: button.id)
        }
        for id in ids {
            try records.deleteDeck(id: id)
        }
        workspace.removeReferences(profile: profile, decks: ids)
        if let deck = preferences.activeDeckID, ids.contains(deck) {
            preferences.activeDeckID = nil
        }
        let kept = Array(records.buttonRecords.values)
        for button in kept {
            let bindings = button.bindings.filter { binding in
                switch LocalNavigation(binding: binding) {
                case let .deck(id): !ids.contains(id)
                case let .folder(id): !folders.contains(id)
                case let .profile(id): id != profile
                default: true
                }
            }
            if bindings != button.bindings {
                let next = try DeckButton(id: button.id, deckID: button.deckID, title: button.title,
                                          position: button.position, appearance: button.appearance,
                                          isEnabled: button.isEnabled, bindings: bindings)
                try records.updateButton(next, replacing: button)
            }
        }
    }
}

private extension DeckButton {
    func preventsTransfer(of id: DeckID) -> Bool {
        bindings.contains { binding in
            switch LocalNavigation(binding: binding) {
            case .folder: deckID == id
            case let .deck(target): (target == id) != (deckID == id)
            default: false
            }
        }
    }
}
