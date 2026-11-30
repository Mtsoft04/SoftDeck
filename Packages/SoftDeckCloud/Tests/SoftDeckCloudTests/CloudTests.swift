import Foundation
import ImageIO
@testable import SoftDeckCloud
import SoftDeckModels
import SoftDeckSecurity
import SoftDeckStorage
import Testing

@Test func encryptedWorkspaceBindsMetadataAndRejectsTampering() throws {
    let workspace = UUID()
    let key = CloudKey.generate()
    let data = Data("local-content".utf8)
    let one = try EncryptedWorkspace.seal(data, key: key, workspace: workspace, purpose: .backup)
    let two = try EncryptedWorkspace.seal(data, key: key, workspace: workspace,
                                          transaction: one.transaction, purpose: .backup)
    #expect(one.ciphertext != two.ciphertext)
    let recovered = try CloudKey(recoveryCode: key.recoveryCode)
    #expect(try one.open(key: recovered, workspace: workspace, purpose: .backup) == data)
    #expect(throws: CloudFailure.wrongWorkspace) {
        try one.open(key: key, workspace: UUID(), purpose: .backup)
    }
    #expect(throws: CloudFailure.integrityFailure) {
        try one.open(key: CloudKey.generate(), workspace: workspace, purpose: .backup)
    }
    var fields = try #require(try JSONSerialization.jsonObject(with: one.encoded()) as? [String: Any])
    fields["revision"] = 17
    let changed = try EncryptedWorkspace.decode(JSONSerialization.data(withJSONObject: fields))
    #expect(throws: CloudFailure.integrityFailure) {
        try changed.open(key: key, workspace: workspace, purpose: .backup)
    }
}

private actor FixtureCloud: CloudProvider {
    var stored: EncryptedWorkspace?
    var commits: [UUID: Int64] = [:]
    var loseReply = false

    func dropNextAcknowledgement() {
        loseReply = true
    }

    func fetch(workspace _: UUID) -> WorkspaceHead {
        WorkspaceHead(revision: stored?.revision ?? 0, envelope: stored)
    }

    func commit(_ change: EncryptedWorkspace, base: Int64) throws -> Int64 {
        if let previous = commits[change.transaction] {
            return previous
        }
        guard base == (stored?.revision ?? 0) else { throw CloudFailure.conflict }
        stored = change
        commits[change.transaction] = change.revision
        if loseReply {
            loseReply = false
            throw CloudFailure.unavailable
        }
        return change.revision
    }
}

@Test func outboxRetriesDurableCiphertextAfterALostAcknowledgement() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "outbox.json")
    let provider = FixtureCloud()
    let id = UUID()
    let key = CloudKey.generate()
    let first = try CloudOutbox(file: file, workspace: id, provider: provider)
    let contents = Data("sensitive-local-content".utf8)
    try await first.queue(contents, key: key)
    let disk = try Data(contentsOf: file)
    #expect(disk.range(of: contents) == nil)
    await provider.dropNextAcknowledgement()
    await #expect(throws: CloudFailure.unavailable) { try await first.flush(key: key) }
    let reopened = try CloudOutbox(file: file, workspace: id, provider: provider)
    #expect(await reopened.hasPending)
    #expect(try await reopened.flush(key: key) == 1)
    #expect(await reopened.hasPending == false)
    #expect(await provider.commits.count == 1)
}

@Test func outboxKeepsConflictedDraftUntilAnExplicitDecision() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let provider = FixtureCloud()
    let workspace = UUID()
    let key = CloudKey.generate()
    let one = try CloudOutbox(file: directory.appending(path: "one"), workspace: workspace, provider: provider)
    let two = try CloudOutbox(file: directory.appending(path: "two"), workspace: workspace, provider: provider)
    try await one.queue(Data([1]), key: key)
    try await two.queue(Data([2]), key: key)
    _ = try await one.flush(key: key)
    await #expect(throws: CloudFailure.conflict) { try await two.flush(key: key) }
    let remote = try #require(try await two.preview(key: key))
    #expect(remote.contents == Data([1]))
    await #expect(throws: CloudFailure.pending) { try await two.accept(remote, discardingPending: false) }
    #expect(await two.hasPending)
    try await two.accept(remote, discardingPending: true)
    #expect(await two.committedRevision == 1)
}

@Test func backupRestoresAsCopiesAndPreservesOriginalProfiles() async throws {
    let library = try await SwiftDataLibrary.open(inMemory: true)
    let now = Date()
    let profile = try Profile(id: ProfileID(), name: "Original", createdAt: now, updatedAt: now)
    let deck = try Deck(id: DeckID(), profileID: profile.id, name: "Deck",
                        layout: GridLayout(rows: 1, columns: 1), createdAt: now, updatedAt: now)
    try await library.initializeIfNeeded(InitialLibrary(profiles: [profile], decks: [deck], buttons: []),
                                         appearance: .dark)
    _ = try await library.createFolder(profile: profile.id, parent: nil, name: "Folder")
    let icon = try #require(IconReference(rawValue: "asset.test-image"))
    let button = try DeckButton(
        id: ButtonID(), deckID: deck.id, title: "Tile", position: GridPosition(row: 0, column: 0),
        appearance: ButtonAppearance(icon: icon)
    )
    let document = try DeckDocument(deck: deck, buttons: [button], images: [icon.rawValue: imageFixture()])
    try await library.saveDeckDocument(document, replacing: library.deckDocument(id: deck.id))
    let key = CloudKey.generate()
    let file = try await CloudBackup.create(library: library, key: key, workspace: UUID())
    let preview = try CloudBackup.preview(file, key: key)
    #expect(preview.profiles.first?.folders.count == 1)
    #expect(try await library.restorePortableWorkspace(preview) == 1)
    let profiles = try await library.profileLibrary()
    #expect(profiles.count == 2)
    #expect(profiles.contains { $0.profile.id == profile.id })
    #expect(Set(profiles.flatMap(\.folders).map(\.id)).count == 2)
    let copy = try #require(profiles.first { $0.profile.id != profile.id })
    let copiedDeck = try #require(copy.decks.first { $0.name == deck.name })
    let restored = try await library.deckDocument(id: copiedDeck.id)
    let restoredIcon = try #require(restored.buttons.first?.appearance.icon)
    #expect(restored.deck.id != deck.id)
    #expect(restored.images[restoredIcon.rawValue]?.isEmpty == false)
    #expect(try await library.deckDocument(id: deck.id) == document)
}

private func imageFixture() throws -> Data {
    let context = try #require(CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                                         space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    let image = try #require(context.makeImage())
    let bytes = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    try #require(CGImageDestinationFinalize(destination))
    return bytes as Data
}

@Test func supabaseRejectsArbitraryOriginsAndPrivilegedKeys() {
    let key = "sb_publishable_fixture-not-a-credential"
    #expect(throws: CloudFailure.invalidConfiguration) {
        try SupabaseCloud(origin: "https://127.0.0.1", publishableKey: key)
    }
    #expect(throws: CloudFailure.invalidConfiguration) {
        try SupabaseCloud(origin: "https://abcdefghijklmnopqrst.supabase.co.example.org", publishableKey: key)
    }
    #expect(throws: CloudFailure.invalidConfiguration) {
        try SupabaseCloud(origin: "https://abcdefghijklmnopqrst.supabase.co", publishableKey: "sb_secret_fixture")
    }
}

@Test func localDailyBackupsRetainSevenAndNeverReplaceSameDay() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let library = try await SwiftDataLibrary.open(inMemory: true)
    let archive = LocalBackupArchive(directory: root)
    let workspace = UUID()
    let key = CloudKey.generate()
    for day in 0 ..< 9 {
        let now = Date(timeIntervalSince1970: Double(day) * 86400)
        _ = try await archive.createIfDue(library: library, key: key, workspace: workspace, now: now)
    }
    let now = Date(timeIntervalSince1970: 8 * 86400)
    let entries = try await archive.createIfDue(library: library, key: key, workspace: workspace, now: now)
    let first = try #require(entries.first)
    let original = try Data(contentsOf: first)
    _ = try await archive.createIfDue(library: library, key: key, workspace: workspace, now: now + 60)
    #expect(entries.count == 7)
    #expect(try Data(contentsOf: first) == original)
    #expect(try CloudBackup.preview(original, key: key).profiles.isEmpty)
}

private actor FixtureSecureStorage: SecureStorage {
    private var entries: [SecureStorageKey: Data] = [:]

    func read(_ key: SecureStorageKey) -> Data? {
        entries[key]
    }

    func write(_ data: Data, for key: SecureStorageKey) {
        entries[key] = data
    }

    func remove(_ key: SecureStorageKey) {
        entries[key] = nil
    }
}

@Test func registeredWorkspaceKeyCanBeRecoveredFromScopedSecureStorage() async throws {
    let storage = FixtureSecureStorage()
    let workspace = UUID()
    let key = CloudKey.generate()
    try await CloudKeyVault(store: storage).save(key, workspace: workspace)

    let freshVault = CloudKeyVault(store: storage)
    let recovered = try #require(try await freshVault.load(workspace: workspace))
    let envelope = try EncryptedWorkspace.seal(Data([1]), key: key, workspace: workspace, purpose: .backup)
    #expect(try envelope.open(key: recovered, workspace: workspace, purpose: .backup) == Data([1]))
    #expect(try await freshVault.load(workspace: UUID()) == nil)
}

@Test func staleLocalOutboxCannotOverwriteAnUnsentDraft() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "outbox.json")
    let workspace = UUID()
    let provider = FixtureCloud()
    let key = CloudKey.generate()
    let first = try CloudOutbox(file: file, workspace: workspace, provider: provider)
    let second = try CloudOutbox(file: file, workspace: workspace, provider: provider)
    try await first.queue(Data([1]), key: key)
    await #expect(throws: CloudFailure.conflict) { try await second.queue(Data([2]), key: key) }
    #expect(try await second.flush(key: key) == 1)
    #expect(try await first.preview(key: key)?.contents == Data([1]))
}

@Test func supabaseRequiresAuthenticationForTheWorkspaceDataAPI() async throws {
    let account = UUID()
    let workspace = UUID()
    let client = try SupabaseCloud(
        origin: "https://abcdefghijklmnopqrst.supabase.co", publishableKey: "sb_publishable_fixture"
    ) { request in
        let url = try #require(request.url)
        #expect(request.value(forHTTPHeaderField: "apikey") == "sb_publishable_fixture")
        if url.path == "/auth/v1/token" {
            #expect(url.query == "grant_type=password")
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            let bytes = try #require(request.httpBody)
            let credentials = try JSONDecoder().decode([String: String].self, from: bytes)
            #expect(credentials["email"] == "owner@example.invalid")
            return (Data(#"{ "access_token": "fixture-token", "user": { "id": "\#(account)" } }"#.utf8), 200)
        }
        #expect(url.path == "/rest/v1/softdeck_workspaces")
        #expect(url.query?.contains("id=eq." + workspace.uuidString) == true)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token")
        return (Data(#"[{ "revision": 0, "envelope": null }]"#.utf8), 200)
    }
    await #expect(throws: CloudFailure.unauthenticated) { try await client.fetch(workspace: workspace) }
    let signedIn = try await client.signIn(email: "owner@example.invalid", password: "fixture-value")
    #expect(signedIn.account == account)
    let head = try await signedIn.fetch(workspace: workspace)
    #expect(head.revision == 0)
    #expect(head.envelope == nil)
}
