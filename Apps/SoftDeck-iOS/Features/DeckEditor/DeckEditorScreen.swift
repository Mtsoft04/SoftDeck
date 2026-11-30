import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckStorage
import SwiftUI

struct DeckEditorScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var editor: DeckEditorModel?
    @State private var recovery: DeckDocument?
    @State private var loadingProblem = false
    @State private var drafts: DeckDrafts?
    let library: LibraryModel
    let deckID: DeckID

    var body: some View {
        NavigationStack {
            if let editor, let drafts {
                DeckEditorWorkspace(editor: editor, library: library, drafts: drafts, recovery: $recovery)
            } else if loadingProblem {
                ContentUnavailableView(localized("Unable to show this deck"), systemImage: "square.grid.2x2")
                    .toolbar { Button(localized("Close")) { dismiss() } }
            } else {
                ProgressView(localized("Loading library"))
            }
        }
        .interactiveDismissDisabled()
        .task {
            library.suspendControl(for: deckID)
            guard editor == nil else { return }
            do {
                let original = try await library.editorDocument(deckID)
                let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                       appropriateFor: nil, create: true)
                let drafts = DeckDrafts(directory: root.appending(path: "SoftDeckEditorDrafts"))
                let session = DeckEditorModel(document: original)
                do {
                    recovery = try await drafts.load(for: original)
                } catch {
                    session.problem = localized("Could not recover this draft. The saved deck is available.")
                }
                try Task.checkCancellation()
                self.drafts = drafts
                editor = session
            } catch is CancellationError {
                return
            } catch {
                loadingProblem = true
            }
        }
        .onDisappear { library.resumeControl(for: deckID) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, let editor, let drafts, recovery == nil, editor.isDirty {
                let snapshot = editor.document
                let revision = editor.revision
                Task { try? await drafts.save(snapshot, replacing: editor.original, revision: revision) }
            }
        }
    }
}

struct DeckImportPreview: Identifiable {
    let document: DeckDocument

    var id: DeckID {
        document.deck.id
    }
}

struct DeckImportConfirmation: View {
    @Environment(\.dismiss) private var dismiss
    @State private var preview: DeckEditorModel
    let insert: () -> Void

    init(document: DeckDocument, insert: @escaping () -> Void) {
        let editor = DeckEditorModel(document: document)
        editor.togglePreview()
        _preview = State(initialValue: editor)
        self.insert = insert
    }

    var body: some View {
        let document = preview.document
        NavigationStack {
            VStack(alignment: .leading, spacing: SDSpacing.standard.rawValue) {
                Text(localized("%lld buttons, %lld images, %lld rows × %lld columns. Unsupported actions are disabled.",
                               document.buttons.count, document.images.count, document.deck.layout.rows,
                               document.deck.layout.columns))
                    .font(.footnote)
                DeckEditorCanvas(editor: preview) { _, _ in }
            }
            .padding(SDSpacing.standard.rawValue)
            .sdScreen()
            .navigationTitle(document.deck.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Import as New Deck"), action: insert)
                }
            }
        }
    }
}
