import Foundation
import SoftDeckStorage

public enum CloudBackup {
    public static func create(library: SwiftDataLibrary, key: CloudKey, workspace: UUID) async throws -> Data {
        let portable = try await library.portableWorkspace()
        return try EncryptedWorkspace.seal(portable, key: key, workspace: workspace, purpose: .backup).encoded()
    }

    public static func preview(_ bytes: Data, key: CloudKey) throws -> PortableWorkspace {
        let envelope = try EncryptedWorkspace.decode(bytes)
        let data = try envelope.open(key: key, workspace: envelope.workspace, purpose: .backup)
        return try PortableWorkspace.decode(data)
    }
}
