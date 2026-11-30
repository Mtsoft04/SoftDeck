import Foundation
import Observation
import SoftDeckCloud
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage

enum StudioRoute: Hashable {
    case overview, deck(DeckID), macros, integrations, plugins, assets, devices, history, resources
}

enum StudioSaveStatus: String {
    case saved, pending, saving, failed, conflict
}

@MainActor
@Observable
final class StudioController {
    let open: @Sendable () async throws -> (SwiftDataLibrary, URL)
    let allowsDailyBackups: Bool
    private(set) var store: SwiftDataLibrary?
    private(set) var workspace: [ProfileLibrarySummary] = []
    private(set) var editor: DeckEditorModel?
    var route: StudioRoute? = .overview
    var profile: ProfileID?
    var notice: String?
    private(set) var status: StudioSaveStatus = .saved
    private(set) var history: [StudioDeckRevision] = []
    private(set) var recovered: DeckDocument?
    private(set) var publication: ControlStudioDeck?
    private(set) var publicationName: String?
    private(set) var loading = false
    private var directory: URL?
    private var base: StudioDeckRecord?
    private var drafts: DeckDrafts?
    private var selection = UUID()
    private var pendingSave: Task<Void, Never>?
    private var writing = false
    private var savedRevision = 0
    private var failedRecovery = false
    private(set) var grants: Set<SessionID> = []

    init(
        allowsDailyBackups: Bool = true,
        open: @escaping @Sendable () async throws -> (SwiftDataLibrary, URL) = StudioController.openLocal
    ) {
        self.allowsDailyBackups = allowsDailyBackups
        self.open = open
    }

    func load() async {
        guard store == nil, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let (library, path) = try await open()
            store = library
            directory = path
            try await refresh()
            if allowsDailyBackups {
                Task { await LocalBackupSchedule.runIfEnabled(library: library) }
            }
        } catch { notice = agentText("Could not open the Studio workspace.") }
    }

    func refresh() async throws {
        guard let store else { return }
        workspace = try await store.profileLibrary()
        if !workspace.contains(where: { $0.profile.id == profile }) {
            profile = workspace.first?.profile.id
        }
    }

    func select(_ id: DeckID) async {
        guard let store, let directory, editor?.document.deck.id != id else { return }
        if !writing {
            pendingSave?.cancel()
            await save()
        }
        guard !writing, status == .saved else {
            if status == .pending, !writing {
                queueSave()
            }
            route = editor.map { .deck($0.document.deck.id) } ?? .overview
            return
        }
        let request = UUID()
        selection = request
        do {
            let next = try await store.studioDeck(id)
            let journal = DeckDrafts(directory: directory)
            guard selection == request else { return }
            base = next
            drafts = journal
            let newEditor = DeckEditorModel(document: next.document)
            newEditor.onMutation = { [weak self] in self?.queueSave() }
            editor = newEditor
            savedRevision = 0
            profile = next.document.deck.profileID
            status = .saved
            notice = nil
            recovered = nil
            do {
                let candidate = try await journal.load(for: next.document)
                guard selection == request, !Task.isCancelled else { return }
                recovered = candidate
                failedRecovery = false
            } catch {
                guard selection == request, !Task.isCancelled else { return }
                failedRecovery = true
                status = .conflict
                notice = agentText("A recovery draft has a different base revision.")
            }
            let entries = try await store.studioHistory(id)
            if selection == request, !Task.isCancelled {
                history = entries
            }
        } catch { notice = agentText("Could not load this Deck.") }
    }

    func queueSave() {
        guard status != .conflict, recovered == nil, let editor, editor.revision != savedRevision else { return }
        status = .pending
        if writing {
            return
        }
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(550))
                try Task.checkCancellation()
                await self?.save()
            } catch {}
        }
    }

    func save() async {
        guard let store, let editor, let base, let drafts, !writing,
              editor.revision != savedRevision, recovered == nil, status != .conflict else { return }
        writing = true
        status = .saving
        let version = editor.revision
        let session = selection
        defer {
            writing = false
            if selection == session, self.editor?.revision != version, status == .saved {
                queueSave()
            }
        }
        do {
            guard !failedRecovery else { throw RepositoryFailure.conflict }
            let replacement = try editor.finalized(now: Date())
            try await drafts.save(replacement, replacing: base.document, revision: version)
            let updated = try await store.commitStudioDeck(replacement, replacing: base)
            guard selection == session else { return }
            self.base = updated
            savedRevision = version
            if publication?.deck == updated.document.deck.id {
                updatePublication(updated, resetGrants: false)
            }
            if editor.revision == version {
                try? await drafts.remove(updated.document.deck.id)
            }
            status = .saved
            history = try await store.studioHistory(updated.document.deck.id)
            try await refresh()
        } catch RepositoryFailure.conflict {
            status = .conflict
        } catch is CancellationError {
            status = .pending
        } catch {
            status = .failed
            notice = agentText("Could not save the Studio changes.")
        }
    }

    func recover() {
        guard let recovered else { return }
        editor?.restore(recovered)
        self.recovered = nil
        queueSave()
    }

    func discardRecovery() async {
        guard let editor, let drafts else { return }
        do {
            try await drafts.remove(editor.document.deck.id)
            recovered = nil
            failedRecovery = false
            status = .saved
            notice = nil
        } catch { notice = agentText("Could not remove this recovery draft.") }
    }

    func reloadSaved() async {
        guard let id = editor?.document.deck.id, !writing else { return }
        await discardRecovery()
        editor = nil
        base = nil
        status = .saved
        await select(id)
    }

    func createProfile(_ name: String, replacing previous: Profile? = nil) async {
        guard let store else { return }
        do {
            let created = try await store.saveWorkspaceProfile(
                previous: previous, name: name, description: nil, appearance: nil
            )
            try await refresh()
            profile = created.id
        } catch { notice = agentText("Could not save this Profile.") }
    }

    func createDeck(_ name: String, folder: Bool, parent: FolderID? = nil) async {
        guard let profile, let store else { return }
        do {
            let id: DeckID
            if folder {
                id = try await store.createFolder(profile: profile, parent: parent, name: name).deckID
            } else {
                let now = Date()
                let deck = try Deck(id: DeckID(), profileID: profile, name: name,
                                    layout: GridLayout(rows: 3, columns: 4), createdAt: now, updatedAt: now)
                try await store.createDeck(deck)
                id = deck.id
            }
            try await refresh()
            route = .deck(id)
        } catch { notice = agentText("Could not create this Deck or Folder.") }
    }

    func remove(_ target: StudioRemoval) async {
        guard let store, !writing else { return }
        let current = editor?.document.deck
        let affected = current.map { target.includes($0) } ?? false
        if affected {
            pendingSave?.cancel()
        }
        do {
            switch target {
            case let .profile(id): try await store.deleteProfileAndContents(id: id)
            case let .folder(folder): try await store.deleteFolder(id: folder.id, subtree: false)
            case let .deck(id): try await store.deleteWorkspaceDeck(id)
            }
            if affected, let current {
                try? await drafts?.remove(current.id)
                selection = UUID()
                editor = nil
                base = nil
                history = []
                recovered = nil
                status = .saved
                route = .overview
            }
            if let published = publication, try await store.deck(id: published.deck) == nil {
                stopSharing()
            }
            try await refresh()
        } catch {
            notice = agentText("Could not remove this item.")
            if affected {
                queueSave()
            }
        }
    }

    func importDeck(_ document: DeckDocument) async {
        guard let profile, let store else { return }
        do {
            let clone = try DeckEditorModel.cloned(document, to: profile, now: Date())
            try await store.insertDeckDocument(clone)
            try await refresh()
            route = .deck(clone.deck.id)
        } catch { notice = agentText("Could not import this Deck.") }
    }
}

extension StudioController {
    func resolveWithCopy() async {
        guard let editor, let store, !writing else { return }
        do {
            let source: DeckDocument
            if failedRecovery {
                guard let recovered = try await drafts?.loadForCopy(of: editor.document.deck) else {
                    throw RepositoryFailure.notFound
                }
                source = recovered
            } else {
                source = editor.document
            }
            let copy = try DeckEditorModel.cloned(source, to: source.deck.profileID, now: Date())
            try await store.insertDeckDocument(copy)
            await discardRecovery()
            self.editor = nil
            base = nil
            try await refresh()
            route = .deck(copy.deck.id)
        } catch { notice = agentText("Could not save a copy of the Deck.") }
    }
}

extension StudioController {
    nonisolated static func openLocal() async throws -> (SwiftDataLibrary, URL) {
        let base: URL = if let token = AgentDependencies.uiTestToken {
            FileManager.default.temporaryDirectory.appending(path: "SoftDeckStudio-" + token.uuidString)
        } else {
            try applicationSupport()
        }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let library = try await SwiftDataLibrary.open(at: base.appending(path: "Studio.store"))
        return (library, base.appending(path: "Drafts"))
    }

    private nonisolated static func applicationSupport() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true).appending(path: "SoftDeck Studio")
    }
}

extension StudioController {
    func publish() async {
        guard let id = editor?.document.deck.id, let store else { return }
        do {
            await save()
            guard status == .saved else { return }
            let saved = try await store.studioDeck(id)
            updatePublication(saved, resetGrants: true)
        } catch { notice = agentText("Could not publish the saved Deck.") }
    }

    private func updatePublication(_ saved: StudioDeckRecord, resetGrants: Bool) {
        do {
            let bytes = try saved.document.exported(allowing: [], portableResources: true)
            publication = try ControlStudioDeck(deck: saved.document.deck.id, revision: saved.sequence, document: bytes)
            publicationName = saved.document.deck.name
            if resetGrants { grants = [] }
            notice = nil
        } catch {
            stopSharing()
            notice = agentText("This Deck is too large for LAN sharing. Export a file instead.")
        }
    }

    func stopSharing() {
        publication = nil
        publicationName = nil
        grants = []
    }

    func retainSessions(_ ids: Set<SessionID>) {
        grants.formIntersection(ids)
    }

    func grant(_ allowed: Bool, to session: SessionID, active: Set<SessionID>) {
        retainSessions(active)
        if allowed {
            guard publication != nil, active.contains(session) else { return }
            grants.insert(session)
        } else {
            grants.remove(session)
        }
    }

    func sharedSnapshot(
        for session: AuthenticatedSession, sessions: [ControlSessionSummary]
    ) throws -> ControlStudioDeck {
        guard grants.contains(session.id), sessions.contains(where: { $0.session == session }),
              let publication else { throw ControlFailure.unauthorized }
        return publication
    }
}

enum StudioRemoval {
    case profile(ProfileID)
    case deck(DeckID)
    case folder(Folder)

    func includes(_ deck: Deck) -> Bool {
        switch self {
        case let .profile(id): deck.profileID == id
        case let .deck(id): deck.id == id
        case let .folder(folder): deck.id == folder.deckID
        }
    }
}
