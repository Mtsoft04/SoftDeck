import CryptoKit
import Foundation
import SoftDeckModels

public struct StudioDeckRevision: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let deckID: DeckID
    public let sequence: Int
    public let date: Date
    public let difference: StudioDeckDifference
}

public struct StudioDeckDifference: Codable, Equatable, Sendable {
    public let added: Int
    public let removed: Int
    public let modified: Int
    public let moved: Int
    public let layoutChanged: Bool
    public let nameChanged: Bool
    public let assetsChanged: Bool

    public init(from previous: DeckDocument, to next: DeckDocument) {
        let former = Dictionary(uniqueKeysWithValues: previous.buttons.map { ($0.id, $0) })
        let current = Dictionary(uniqueKeysWithValues: next.buttons.map { ($0.id, $0) })
        added = current.keys.count { former[$0] == nil }
        removed = former.keys.count { current[$0] == nil }
        modified = next.buttons.count { item in
            former[item.id].map {
                $0.title != item.title || $0.appearance != item.appearance
                    || $0.bindings != item.bindings || $0.isEnabled != item.isEnabled
            } ?? false
        }
        moved = next.buttons.count { item in former[item.id].map { $0.position != item.position } ?? false }
        layoutChanged = previous.deck.layout != next.deck.layout
        nameChanged = previous.deck.name != next.deck.name
        assetsChanged = previous.images != next.images
    }
}

public struct StudioDeckRecord: Equatable, Sendable {
    public let document: DeckDocument
    public let sequence: Int
}

struct StudioFollow: Codable, Sendable {
    let agent: DeviceID
    let deck: DeckID
    let revision: Int
    let digest: Data
}

struct StudioLedger: Codable, Sendable {
    var entries: [StudioDeckRevision] = []
    var sequences: [DeckID: Int] = [:]
    var followed: [DeckID: StudioFollow]?

    mutating func retain(_ ids: Set<DeckID>) {
        entries.removeAll { !ids.contains($0.deckID) }
        sequences = sequences.filter { ids.contains($0.key) }
        followed = followed?.filter { ids.contains($0.key) }
    }
}

public extension SwiftDataLibrary {
    func studioDeck(_ id: DeckID) throws -> StudioDeckRecord {
        let state = try current()
        return try StudioDeckRecord(document: Self.document(id: id, in: state),
                                    sequence: state.studio.sequences[id, default: 0])
    }

    func studioHistory(_ id: DeckID) throws -> [StudioDeckRevision] {
        try current().studio.entries.filter { $0.deckID == id }
    }

    /// The base document and revision are compared in the same durable transaction.
    func commitStudioDeck(
        _ updated: DeckDocument, replacing base: StudioDeckRecord, now: Date = Date()
    ) throws -> StudioDeckRecord {
        let identifier = base.document.deck.id
        guard updated.deck.id == identifier, updated.deck.profileID == base.document.deck.profileID else {
            throw RepositoryFailure.invalidOwner
        }
        try updated.validateImages()
        return try commit { state in
            guard state.studio.sequences[identifier, default: 0] == base.sequence,
                  try Self.document(id: identifier, in: state) == base.document,
                  base.sequence < Int.max else { throw RepositoryFailure.conflict }
            guard updated != base.document else { return base }

            try Self.install(updated, replacing: base.document, in: &state)
            if let index = state.workspace.folders.firstIndex(where: { $0.deckID == identifier }) {
                state.workspace.folders[index].name = updated.deck.name
            }
            let sequence = base.sequence + 1
            state.studio.sequences[identifier] = sequence
            let delta = StudioDeckDifference(from: base.document, to: updated)
            let entry = StudioDeckRevision(id: UUID(), deckID: identifier, sequence: sequence, date: now,
                                           difference: delta)
            state.studio.entries.insert(entry, at: 0)
            state.studio.entries = Array(state.studio.entries.prefix(256))
            return StudioDeckRecord(document: updated, sequence: sequence)
        }
    }
}

public extension SwiftDataLibrary {
    func hasStudioFollow(from agent: DeviceID) throws -> Bool {
        try current().studio.followed?.values.contains { $0.agent == agent } ?? false
    }

    func isFollowingStudioDeck(_ deck: DeckID) throws -> Bool {
        try current().studio.followed?[deck] != nil
    }

    func stopStudioFollow(_ deck: DeckID) throws {
        _ = try commit { $0.studio.followed?.removeValue(forKey: deck) }
    }

    /// Downloads apply atomically. A local edit stays intact and requires an explicit decision to stop following.
    @discardableResult
    func applyStudioPublication(
        _ source: DeckDocument, revision: Int, agent: DeviceID, followIn profile: ProfileID? = nil
    ) throws -> Bool {
        guard revision >= 0 else { throw RepositoryFailure.conflict }
        try source.validateImages()
        let currentState = try current()
        func matching(in state: LocalLibraryState) -> [DeckID: StudioFollow] {
            state.studio.followed?.filter { id, follow in
                follow.agent == agent && follow.deck == source.deck.id &&
                    (profile == nil || profile == state.records.deck(id: id)?.profileID)
            } ?? [:]
        }
        let previous = matching(in: currentState)
        guard previous.values.contains(where: { $0.revision < revision }) ||
            (previous.isEmpty && profile != nil) else { return false }

        return try commit { state in
            let matches = matching(in: state)
            var entries = state.studio.followed ?? [:]
            for (id, follow) in matches where follow.revision < revision {
                let current = try Self.document(id: id, in: state)
                guard try Self.syncDigest(current) == follow.digest else { throw RepositoryFailure.conflict }
                let update = try Self.followingDocument(source, with: current.deck)
                try Self.install(update, replacing: current, in: &state)
                if let index = state.workspace.folders.firstIndex(where: { $0.deckID == id }) {
                    state.workspace.folders[index].name = update.deck.name
                }
                entries[id] = StudioFollow(agent: agent, deck: source.deck.id, revision: revision,
                                           digest: try Self.syncDigest(update))
            }
            if matches.isEmpty, let profile {
                let id = DeckID()
                let now = Date()
                let local = try Deck(id: id, profileID: profile, name: source.deck.name, layout: source.deck.layout,
                                     createdAt: now, updatedAt: now)
                let document = try Self.followingDocument(source, with: local)
                try Self.install(document, replacing: nil, in: &state)
                entries[id] = StudioFollow(agent: agent, deck: source.deck.id, revision: revision,
                                           digest: try Self.syncDigest(document))
                state.preferences.activeProfileID = profile
                state.preferences.activeDeckID = id
            }
            state.studio.followed = entries
            return true
        }
    }

    private static func syncDigest(_ document: DeckDocument) throws -> Data {
        try Data(SHA256.hash(data: document.encoded()))
    }

    private static func followingDocument(_ source: DeckDocument, with target: Deck) throws -> DeckDocument {
        let deck = try Deck(id: target.id, profileID: target.profileID, name: source.deck.name,
                            layout: source.deck.layout, sortOrder: target.sortOrder, createdAt: target.createdAt,
                            updatedAt: max(target.updatedAt, source.deck.updatedAt))
        func mapped<Tag: Sendable>(_ id: Identifier<Tag>) -> Identifier<Tag> {
            let input = Data((target.id.rawValue.uuidString + id.rawValue.uuidString).utf8)
            var bytes = Array(SHA256.hash(data: input).prefix(16))
            bytes[6] = (bytes[6] & 0x0F) | 0x80
            bytes[8] = (bytes[8] & 0x3F) | 0x80
            return Identifier(UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                                          bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14],
                                          bytes[15])))
        }
        let buttons = try source.buttons.map { button in
            let bindings = try button.bindings.map {
                try ActionBinding(id: mapped($0.id), typeID: $0.typeID, trigger: $0.trigger,
                                  configuration: $0.configuration, executionOrder: $0.executionOrder,
                                  isEnabled: $0.isEnabled)
            }
            return try DeckButton(id: mapped(button.id), deckID: deck.id, title: button.title,
                                  position: button.position, appearance: button.appearance, isEnabled: button.isEnabled,
                                  bindings: bindings)
        }
        return try DeckDocument(deck: deck, buttons: buttons, images: source.images)
    }
}
