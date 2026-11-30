import Foundation
import SoftDeckModels

public struct ProfileDocument: Sendable {
    public static let byteLimit = 32 * 1024 * 1024
    public let profile: Profile
    public let decks: [DeckDocument]
    public let folders: [Folder]
    public let preferences: ProfilePreferences

    public init(profile: Profile, decks: [DeckDocument], folders: [Folder], preferences: ProfilePreferences = .init()) {
        self.profile = profile
        self.decks = decks
        self.folders = folders
        self.preferences = preferences
    }

    public func encodePortable(allowing audio: Set<ActionTypeID>) throws -> Data {
        try validate()
        let payloads = try decks.map { document in
            let clean = try DeckDocument.decode(document.exported(allowing: audio))
            let restored = try restoreNavigation(in: clean, from: document)
            return try restored.encoded()
        }
        let value = try JSONEncoder().encode(Wire(format: 1, profile: StoredProfile(profile), decks: payloads,
                                                  folders: folders, preferences: portablePreferences))
        guard value.count <= Self.byteLimit else { throw WorkspaceError.limitExceeded }
        return value
    }

    public static func decodePortable(_ data: Data, allowing audio: Set<ActionTypeID>) throws -> Self {
        guard data.count <= byteLimit else { throw WorkspaceError.limitExceeded }
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        guard wire.format == 1 else { throw LocalLibraryError.unsupportedVersion }
        guard wire.decks.count <= 128, wire.folders.count <= 128 else { throw WorkspaceError.limitExceeded }
        let raw = try wire.decks.map(DeckDocument.decode)
        let profile = try wire.profile.validated()
        let document = Self(profile: profile, decks: raw, folders: wire.folders, preferences: wire.preferences)
        try document.validate()
        let clean = try zip(raw, wire.decks).map { original, bytes in
            try document.restoreNavigation(in: DeckDocument.importing(bytes, allowing: audio), from: original)
        }
        return Self(profile: profile, decks: clean, folders: wire.folders, preferences: document.portablePreferences)
    }

    private var portablePreferences: ProfilePreferences {
        var next = ProfilePreferences()
        next.accent = preferences.accent
        next.rootDeck = preferences.rootDeck
        next.defaultDeck = preferences.defaultDeck
        return next
    }

    private func validate() throws {
        guard decks.count <= 128, folders.count <= 128 else { throw WorkspaceError.limitExceeded }
        var state = LocalLibraryState()
        try state.records.createProfile(profile)
        for document in decks {
            try state.records.createDeck(document.deck)
            for button in document.buttons {
                try state.records.createButton(button)
            }
        }
        state.workspace.folders = folders
        state.workspace.preferences.profiles[profile.id] = portablePreferences
        try state.workspace.validate(state.records)
    }

    private func restoreNavigation(in sanitized: DeckDocument, from source: DeckDocument) throws -> DeckDocument {
        let buttons = try zip(sanitized.buttons, source.buttons).map { clean, raw in
            let originals = Dictionary(uniqueKeysWithValues: raw.bindings.map { ($0.id, $0) })
            let bindings = clean.bindings.map { binding in
                guard let original = originals[binding.id], let action = LocalNavigation(binding: original),
                      contains(action) else { return binding }
                return original
            }
            return try DeckButton(id: clean.id, deckID: clean.deckID, title: clean.title, position: clean.position,
                                  appearance: clean.appearance, isEnabled: clean.isEnabled, bindings: bindings)
        }
        return try DeckDocument(deck: sanitized.deck, buttons: buttons, images: sanitized.images)
    }

    private func contains(_ action: LocalNavigation) -> Bool {
        switch action {
        case let .profile(id): id == profile.id
        case let .deck(id): decks.contains { $0.deck.id == id }
        case let .folder(id): folders.contains { $0.id == id }
        case .home, .back: true
        }
    }

    func copied(name: String, now: Date, to owner: Profile? = nil) throws -> Self {
        try validate()
        let new = try owner ?? Profile(
            id: ProfileID(), name: name, description: profile.description, icon: profile.icon,
            sortOrder: profile.sortOrder, createdAt: now, updatedAt: now
        )
        let deckIDs = Dictionary(uniqueKeysWithValues: decks.map { ($0.deck.id, DeckID()) })
        let folderIDs = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, FolderID()) })
        let copiedDecks = try decks.map { source in
            let old = source.deck
            guard let deckID = deckIDs[old.id] else { throw WorkspaceError.invalidReference }
            let deck = try Deck(id: deckID, profileID: new.id, name: old.name, layout: old.layout,
                                sortOrder: old.sortOrder, createdAt: now, updatedAt: now)
            let buttons = try source.buttons.map { button in
                let bindings = try button.bindings.map { binding in
                    try copyBinding(binding, profile: new.id, decks: deckIDs, folders: folderIDs)
                }
                return try DeckButton(id: ButtonID(), deckID: deckID, title: button.title, position: button.position,
                                      appearance: button.appearance, isEnabled: button.isEnabled, bindings: bindings)
            }
            return try DeckDocument(deck: deck, buttons: buttons, images: source.images)
        }
        let copiedFolders = try folders.map { folder in
            guard let id = folderIDs[folder.id], let deck = deckIDs[folder.deckID] else {
                throw WorkspaceError.invalidReference
            }
            return Folder(id: id, profileID: new.id, parentID: folder.parentID.flatMap { folderIDs[$0] },
                          deckID: deck, name: folder.name)
        }
        var prefs = portablePreferences
        prefs.rootDeck = prefs.rootDeck.flatMap { deckIDs[$0] }
        prefs.defaultDeck = prefs.defaultDeck.flatMap { deckIDs[$0] }
        return Self(profile: new, decks: copiedDecks, folders: copiedFolders, preferences: prefs)
    }

    private func copyBinding(
        _ binding: ActionBinding, profile new: ProfileID, decks: [DeckID: DeckID], folders: [FolderID: FolderID]
    ) throws -> ActionBinding {
        if let value = LocalNavigation(binding: binding) {
            let mapped: LocalNavigation? = switch value {
            case let .folder(old): folders[old].map(LocalNavigation.folder)
            case let .deck(old): decks[old].map(LocalNavigation.deck)
            case let .profile(old): old == profile.id ? .profile(new) : nil
            case .home, .back: value
            }
            if let mapped {
                return try mapped.binding(order: binding.executionOrder)
            }
        }
        return try ActionBinding(id: ActionBindingID(), typeID: binding.typeID, trigger: binding.trigger,
                                 configuration: binding.configuration, executionOrder: binding.executionOrder,
                                 isEnabled: binding.isEnabled)
    }

    private struct Wire: Codable {
        let format: Int
        let profile: StoredProfile
        let decks: [Data]
        let folders: [Folder]
        let preferences: ProfilePreferences
    }
}

public extension SwiftDataLibrary {
    func profileDocument(id: ProfileID) throws -> ProfileDocument {
        let state = try current()
        guard let profile = state.records.profile(id: id) else { throw RepositoryFailure.notFound }
        return try ProfileDocument(profile: profile, decks: state.records.decks(profileID: id).map {
            try Self.document(id: $0.id, in: state)
        }, folders: state.workspace.folders.filter { $0.profileID == id },
        preferences: state.workspace.preferences.profiles[id, default: .init()])
    }

    func duplicateFolder(_ id: FolderID, name: String) throws {
        try commit { state in
            guard let root = state.workspace.folders.first(where: { $0.id == id }),
                  let profile = state.records.profile(id: root.profileID) else { throw WorkspaceError.invalidReference }
            let members = try state.workspace.folders.filter {
                try state.workspace.lineage($0.id).contains(where: { $0.id == id })
            }
            let detached = members.map { member in
                var result = member
                if member.id == root.id {
                    result.parentID = nil
                }
                return result
            }
            let decks = try members.map { try Self.document(id: $0.deckID, in: state) }
            let source = ProfileDocument(profile: profile, decks: decks, folders: detached)
            let copy = try source.copied(name: name, now: Date(), to: profile)
            guard let top = copy.folders.first(where: { $0.parentID == nil }) else {
                throw WorkspaceError.invalidHierarchy
            }
            for deck in copy.decks {
                try Self.install(deck, replacing: nil, in: &state)
            }
            state.workspace.folders.append(contentsOf: copy.folders)
            guard let index = state.workspace.folders.firstIndex(where: { $0.id == top.id }),
                  let old = state.records.deck(id: top.deckID) else { throw WorkspaceError.invalidHierarchy }
            let renamed = try Deck(id: old.id, profileID: old.profileID, name: name, layout: old.layout,
                                   sortOrder: old.sortOrder, createdAt: old.createdAt, updatedAt: old.updatedAt)
            try state.records.updateDeck(renamed, replacing: old)
            state.workspace.folders[index].name = renamed.name
            state.workspace.folders[index].parentID = root.parentID
        }
    }

    func createProfileCopy(_ document: ProfileDocument, name: String) throws -> ProfileID {
        let copy = try document.copied(name: name, now: Date())
        for deck in copy.decks {
            try deck.validateImages()
        }
        try commit { state in
            try state.records.createProfile(copy.profile)
            for deck in copy.decks {
                try Self.install(deck, replacing: nil, in: &state)
            }
            state.workspace.folders.append(contentsOf: copy.folders)
            state.workspace.preferences.profiles[copy.profile.id] = copy.preferences
        }
        return copy.profile.id
    }
}
