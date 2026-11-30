import Foundation
import SoftDeckStorage

public enum LocalBackupSchedule {
    private static let preference = "softdeck.cloud.local-daily-workspace"

    @MainActor
    public static func runIfEnabled(library: SwiftDataLibrary) async {
        guard let value = UserDefaults.standard.string(forKey: preference), let id = UUID(uuidString: value) else {
            return
        }
        _ = try? await run(library: library, workspace: id)
    }

    @MainActor
    static func select(_ id: UUID?) {
        UserDefaults.standard.set(id?.uuidString, forKey: preference)
    }

    @MainActor
    static var selected: UUID? {
        UserDefaults.standard.string(forKey: preference).flatMap(UUID.init(uuidString:))
    }

    static func run(library: SwiftDataLibrary, workspace: UUID) async throws -> [URL] {
        guard let key = try await CloudKeyVault().load(workspace: workspace) else { throw CloudFailure.invalidKey }
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let path = root.appending(path: "SoftDeck Backups").appending(path: workspace.uuidString)
        return try await LocalBackupArchive(directory: path).createIfDue(
            library: library, key: key, workspace: workspace
        )
    }
}

actor LocalBackupArchive {
    let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    func createIfDue(
        library: SwiftDataLibrary, key: CloudKey, workspace: UUID, now: Date = Date()
    ) async throws -> [URL] {
        let day = Int(floor(now.timeIntervalSince1970 / 86400))
        let output = directory.appending(path: "day-\(day).json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: output.path) {
            let backup = try await CloudBackup.create(library: library, key: key, workspace: workspace)
            _ = try CloudBackup.preview(backup, key: key)
            try Task.checkCancellation()
            let staged = directory.appending(path: ".stage-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: staged) }
            try backup.write(to: staged, options: .atomic)
            do {
                try FileManager.default.linkItem(at: staged, to: output)
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                // A simultaneous run already stored the backup for this day.
            }
        }
        let entries = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )
        let valid = try entries.compactMap { file -> (day: Int, file: URL)? in
            let item = file.deletingPathExtension().lastPathComponent
            let properties = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard properties.isRegularFile == true, properties.isSymbolicLink == false, file.pathExtension == "json",
                  item.hasPrefix("day-"), let number = Int(item.dropFirst(4)) else { return nil }
            return (number, file)
        }
        let sorted = valid.sorted { $0.day > $1.day }
        for archive in sorted.dropFirst(7) {
            try FileManager.default.removeItem(at: archive.file)
        }
        return sorted.prefix(7).map(\.file)
    }
}
