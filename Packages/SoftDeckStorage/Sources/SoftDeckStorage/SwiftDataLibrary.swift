import Foundation
import SoftDeckModels
import SwiftData

public enum LocalLibraryError: String, Error, Sendable {
    case unavailable = "storage.local_unavailable"
    case invalidArchive = "storage.local_invalid_archive"
    case unsupportedVersion = "storage.local_unsupported_version"
    case writeFailed = "storage.local_write_failed"
}

enum LibrarySchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [LibraryDocument.self]
    }

    @Model
    final class LibraryDocument {
        @Attribute(.unique) var key: String
        var archive: Data

        init(archive: Data) {
            key = "local-library"
            self.archive = archive
        }
    }
}

enum LibraryMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [LibrarySchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

public struct InitialLibrary: Sendable {
    public let profiles: [Profile]
    public let decks: [Deck]
    public let buttons: [DeckButton]

    public init(profiles: [Profile], decks: [Deck], buttons: [DeckButton]) {
        self.profiles = profiles
        self.decks = decks
        self.buttons = buttons
    }
}

@ModelActor
public actor SwiftDataLibrary: SettingsRepository {
    private var cachedState: LocalLibraryState?

    public static func open(at url: URL? = nil, inMemory: Bool = false) async throws -> SwiftDataLibrary {
        try await withThrowingTaskGroup(of: SwiftDataLibrary.self) { group in
            group.addTask {
                try Task.checkCancellation()
                let schema = Schema(versionedSchema: LibrarySchemaV1.self)
                let configuration = if let url, !inMemory {
                    ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
                } else {
                    ModelConfiguration("SoftDeckLocal", schema: schema, isStoredInMemoryOnly: inMemory,
                                       cloudKitDatabase: .none)
                }
                do {
                    let container = try ModelContainer(
                        for: schema, migrationPlan: LibraryMigrationPlan.self, configurations: [configuration]
                    )
                    let library = SwiftDataLibrary(modelContainer: container)
                    _ = try await library.current()
                    return library
                } catch let failure as LocalLibraryError {
                    throw failure
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    throw LocalLibraryError.unavailable
                }
            }
            guard let library = try await group.next() else { throw LocalLibraryError.unavailable }
            return library
        }
    }

    public func isInitialized() throws -> Bool {
        try current().seeded
    }

    public func initializeIfNeeded(_ data: InitialLibrary, appearance: ApplicationAppearance) throws {
        guard try !current().seeded else { return }
        try commit { state in
            if state.records.profileRecords.isEmpty {
                for profile in data.profiles {
                    try state.records.createProfile(profile)
                }
                for deck in data.decks {
                    try state.records.createDeck(deck)
                }
                for button in data.buttons {
                    try state.records.createButton(button)
                }
            }
            state.preferences.appearance = appearance
            state.seeded = true
        }
    }

    public func settings() throws -> ApplicationSettings {
        try current().preferences
    }

    public func saveSettings(_ settings: ApplicationSettings) throws {
        try commit { $0.preferences = settings }
    }

    public func deleteProfileAndContents(id: ProfileID) throws {
        try commit { state in
            let folders = Set(state.workspace.folders.filter { $0.profileID == id }.map(\.id))
            state.workspace.folders.removeAll { $0.profileID == id }
            let decks = try Set(state.records.decks(profileID: id).map(\.id))
            try state.removeDecks(decks, folders: folders, profile: id)
            try state.records.deleteProfile(id: id)
            if state.preferences.activeProfileID == id {
                state.preferences.activeProfileID = nil
                state.preferences.activeDeckID = nil
            }
        }
    }

    func current() throws -> LocalLibraryState {
        if let cachedState {
            return cachedState
        }
        do {
            modelContext.autosaveEnabled = false
            let documents = try modelContext.fetch(FetchDescriptor<LibrarySchemaV1.LibraryDocument>())
            guard documents.count < 2 else { throw LocalLibraryError.invalidArchive }
            let state: LocalLibraryState = if let document = documents.first {
                try JSONDecoder().decode(LibraryArchive.self, from: document.archive).restored()
            } else {
                LocalLibraryState()
            }
            cachedState = state
            return state
        } catch let failure as LocalLibraryError {
            throw failure
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LocalLibraryError.invalidArchive
        }
    }

    func commit<Result>(_ mutate: (inout LocalLibraryState) throws -> Result) throws -> Result {
        try Task.checkCancellation()
        var next = try current()
        let result = try mutate(&next)
        try next.workspace.validate(next.records)
        try next.macros.validate()
        try next.integrations.validate()
        try next.plugins.validate()
        next.studio.retain(Set(next.records.deckRecords.keys))
        if !next.images.isEmpty {
            let references = DeckDocument.imageReferences(Array(next.records.buttonRecords.values))
            next.images = next.images.filter { references.contains($0.key) }
        }
        try Task.checkCancellation()
        do {
            let archive = try JSONEncoder().encode(LibraryArchive(next))
            if let row = try modelContext.fetch(FetchDescriptor<LibrarySchemaV1.LibraryDocument>()).first {
                row.archive = archive
            } else {
                modelContext.insert(LibrarySchemaV1.LibraryDocument(archive: archive))
            }
            try modelContext.save()
            cachedState = next
            return result
        } catch {
            modelContext.rollback()
            throw LocalLibraryError.writeFailed
        }
    }
}
