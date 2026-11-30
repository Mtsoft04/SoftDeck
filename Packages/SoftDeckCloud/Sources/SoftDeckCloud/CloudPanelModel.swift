import Foundation
import Observation
import SoftDeckStorage

@MainActor
@Observable
final class CloudPanelModel {
    var workspace = ""
    var recovery = ""
    var visibleCode: String?
    var host = ""
    var publishableKey = ""
    var email = ""
    var password = ""
    var session: SupabaseCloud?
    var outbox: CloudOutbox?
    var pending = false
    var revision: Int64 = 0
    var preview: PortableWorkspace?
    var download: CloudDownload?
    var working = false
    var status: String?
    var backup: CloudBackupFile?
    var automatic: Bool
    var localArchives: [URL] = []

    let library: SwiftDataLibrary
    let allowsDailyBackups: Bool
    private let vault: CloudKeyVault
    private var task: Task<Void, Never>?

    init(library: SwiftDataLibrary, vault: CloudKeyVault = CloudKeyVault(), allowsDailyBackups: Bool = true) {
        self.library = library
        self.vault = vault
        self.allowsDailyBackups = allowsDailyBackups
        automatic = allowsDailyBackups && LocalBackupSchedule.selected != nil
    }

    func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !working else { return }
        working = true
        status = nil
        task = Task {
            do {
                try await operation()
            } catch is CancellationError {
                status = cloudText("Cancelled")
            } catch let failure as CloudFailure {
                status = describe(failure)
            } catch let error as URLError {
                status = error.code == .cancelled ? cloudText("Cancelled") : describe(.pending)
            } catch {
                status = cloudText("Could not complete the cloud operation.")
            }
            await refreshProgress()
            working = false
            task = nil
        }
    }

    func close() {
        task?.cancel()
        password = ""
        visibleCode = nil
        recovery = ""
        preview = nil
        download = nil
        backup = nil
        session = nil
        outbox = nil
        pending = false
        revision = 0
    }

    func generate() {
        let key = CloudKey.generate()
        workspace = UUID().uuidString
        recovery = key.recoveryCode
        visibleCode = recovery
    }

    func signIn() async throws {
        defer { password = "" }
        let provider = try SupabaseCloud(origin: host, publishableKey: publishableKey)
        let result = try await provider.signIn(email: email, password: password)
        try Task.checkCancellation()
        session = result
        outbox = nil
        status = cloudText("Signed in for this session.")
    }

    func signOut() {
        close()
        status = cloudText("Signed out on this device.")
    }

    func chooseAutomatic() async throws {
        guard allowsDailyBackups else { throw CloudFailure.unavailable }
        if automatic {
            LocalBackupSchedule.select(nil)
            automatic = false
            localArchives = []
        } else {
            let id = try workspaceID()
            localArchives = try await LocalBackupSchedule.run(library: library, workspace: id)
            LocalBackupSchedule.select(id)
            automatic = true
        }
    }

    func loadAutomatic() async {
        guard allowsDailyBackups, let id = LocalBackupSchedule.selected else { return }
        localArchives = await (try? LocalBackupSchedule.run(library: library, workspace: id)) ?? []
    }

    func prepareBackup() async throws {
        let id = try workspaceID()
        let key = try await scopedKey(for: id)
        backup = try await CloudBackupFile(bytes: CloudBackup.create(library: library, key: key, workspace: id))
        status = cloudText("Encrypted backup ready to export.")
    }

    func readBackup(from url: URL) async throws {
        preview = nil
        download = nil
        let bytes = try await CloudBackupReader().read(url)
        let envelope = try EncryptedWorkspace.decode(bytes)
        let key = try await scopedKey(for: envelope.workspace)
        preview = try CloudBackup.preview(bytes, key: key)
    }

    func enroll() async throws {
        guard let session else { throw CloudFailure.unauthenticated }
        let id = try workspaceID()
        _ = try await scopedKey(for: id)
        try await session.enroll(id)
        try Task.checkCancellation()
        outbox = try openOutbox(session: session, id: id)
        status = cloudText("Cloud workspace created.")
    }

    func connect() async throws {
        guard let session else { throw CloudFailure.unauthenticated }
        let id = try workspaceID()
        let key = try await scopedKey(for: id)
        let candidate = try openOutbox(session: session, id: id)
        _ = try await candidate.preview(key: key)
        try Task.checkCancellation()
        outbox = candidate
        status = cloudText("Cloud workspace verified.")
    }

    func publish() async throws {
        let (box, key) = try await configuration()
        if await !box.hasPending {
            let contents = try await library.portableWorkspace()
            try await box.queue(contents, key: key)
        }
        let number = try await box.flush(key: key)
        status = cloudText("Cloud version saved: %lld", number)
    }

    func fetch() async throws {
        preview = nil
        download = nil
        let (box, key) = try await configuration()
        if let next = try await box.preview(key: key) {
            preview = try PortableWorkspace.decode(next.contents)
            download = next
        } else {
            status = cloudText("No snapshot has been uploaded.")
        }
    }

    func restore() async throws {
        guard let preview else { return }
        let number = try await library.restorePortableWorkspace(preview)
        self.preview = nil
        status = cloudText("Restored profiles: %lld", number)
    }

    func acceptCloudRevision(discardingPending: Bool) async throws {
        guard let download, let outbox else { throw CloudFailure.unavailable }
        try await outbox.accept(download, discardingPending: discardingPending)
        preview = nil
        self.download = nil
        status = cloudText("Cloud version selected as the next upload base.")
    }

    func saveKey() async throws {
        let id = try workspaceID()
        let key = try CloudKey(recoveryCode: recovery)
        if let current = try await vault.load(workspace: id), current.recoveryCode != key.recoveryCode {
            throw CloudFailure.invalidKey
        }
        try await vault.save(key, workspace: id)
        visibleCode = nil
        recovery = ""
        status = cloudText("Recovery key stored on this device.")
    }

    private func workspaceID() throws -> UUID {
        guard let id = UUID(uuidString: workspace.trimmingCharacters(in: .whitespaces)) else {
            throw CloudFailure.invalidConfiguration
        }
        return id
    }

    private func scopedKey(for id: UUID) async throws -> CloudKey {
        let stored = try await vault.load(workspace: id)
        if !recovery.isEmpty {
            let key = try CloudKey(recoveryCode: recovery)
            guard stored.map({ $0.recoveryCode == key.recoveryCode }) ?? true else { throw CloudFailure.invalidKey }
            return key
        }
        guard let stored else { throw CloudFailure.invalidKey }
        return stored
    }

    private func openOutbox(session: SupabaseCloud, id: UUID) throws -> CloudOutbox {
        guard let account = session.account else { throw CloudFailure.unauthenticated }
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let file = root.appending(path: "SoftDeck Cloud").appending(path: session.host)
            .appending(path: account.uuidString).appending(path: id.uuidString + ".json")
        return try CloudOutbox(file: file, workspace: id, provider: session)
    }

    private func configuration() async throws -> (CloudOutbox, CloudKey) {
        guard let outbox else { throw CloudFailure.unavailable }
        return try await (outbox, scopedKey(for: workspaceID()))
    }

    private func refreshProgress() async {
        pending = await outbox?.hasPending ?? false
        revision = await outbox?.committedRevision ?? 0
    }

    private func describe(_ failure: CloudFailure) -> String {
        switch failure {
        case .conflict:
            cloudText("The cloud changed. Review the remote version; your queued copy is still on this device.")
        case .pending:
            cloudText("Check connectivity and retry. Any queued snapshot stays on this device.")
        case .denied, .unauthenticated:
            cloudText("Sign in with an account that owns this workspace.")
        case .invalidKey, .integrityFailure:
            cloudText("Check the recovery key. This snapshot could not be verified.")
        case .tooLarge:
            cloudText("This snapshot exceeds the supported size.")
        default:
            cloudText("Check the Cloud settings and try again.")
        }
    }
}

private actor CloudBackupReader {
    func read(_ url: URL) throws -> Data {
        let access = url.startAccessingSecurityScopedResource()
        defer {
            if access {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try EditorFiles.read(url, limit: EncryptedWorkspace.maximumFile)
    }
}
