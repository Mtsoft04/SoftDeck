import Foundation
import SoftDeckModels

public struct PortableWorkspace: Sendable {
    public static let maximumBytes = 2 * 1024 * 1024
    public let profiles: [ProfileDocument]

    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= maximumBytes else { throw WorkspaceError.limitExceeded }
        let wire = try JSONDecoder().decode(Wire.self, from: bytes)
        guard wire.schema == 1 else { throw LocalLibraryError.unsupportedVersion }
        guard wire.profiles.count <= 64 else { throw WorkspaceError.limitExceeded }
        let documents = try wire.profiles.map { try ProfileDocument.decodePortable($0, allowing: []) }
        guard Set(documents.map(\.profile.id)).count == documents.count else { throw RepositoryFailure.conflict }
        return Self(profiles: documents)
    }

    struct Wire: Codable {
        let schema: Int
        let profiles: [Data]
    }
}

public extension SwiftDataLibrary {
    func portableWorkspace() throws -> Data {
        let ids = try profiles().map(\.id)
        guard ids.count <= 64 else { throw WorkspaceError.limitExceeded }
        var profiles: [Data] = []
        var total = 0
        for id in ids {
            try Task.checkCancellation()
            let encoded = try profileDocument(id: id).encodePortable(allowing: [])
            total += encoded.count
            guard total <= PortableWorkspace.maximumBytes else { throw WorkspaceError.limitExceeded }
            profiles.append(encoded)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(PortableWorkspace.Wire(schema: 1, profiles: profiles))
        guard bytes.count <= PortableWorkspace.maximumBytes else { throw WorkspaceError.limitExceeded }
        return bytes
    }

    /// Restore portable copies in one transaction, retaining all existing data and local grants.
    func restorePortableWorkspace(_ snapshot: PortableWorkspace) throws -> Int {
        try commit { state in
            for source in snapshot.profiles {
                try Task.checkCancellation()
                let copy = try source.copied(name: source.profile.name, now: Date())
                try state.records.createProfile(copy.profile)
                for document in copy.decks {
                    try document.validateImages()
                    try Self.install(document, replacing: nil, in: &state)
                }
                state.workspace.folders.append(contentsOf: copy.folders)
                state.workspace.preferences.profiles[copy.profile.id] = copy.preferences
            }
            return snapshot.profiles.count
        }
    }
}
