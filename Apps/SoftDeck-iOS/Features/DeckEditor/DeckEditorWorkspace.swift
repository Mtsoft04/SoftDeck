import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

struct DeckEditorWorkspace: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var textSize
    let editor: DeckEditorModel
    let library: LibraryModel
    let drafts: DeckDrafts
    @Binding var recovery: DeckDocument?
    @State private var tile: TileDraft?
    @State private var showGrid = false
    @State private var showDiscard = false
    @State private var showImport = false
    @State private var showExport = false
    @State private var imported: DeckImportPreview?
    @State private var exporter: DeckExport?
    @State private var operationInProgress = false
    @State private var showBulkDelete = false

    private static let audioTypes = Set(ControlAudioAction.allCases.compactMap { ActionTypeID(rawValue: $0.bindingID) })

    var body: some View {
        VStack(spacing: SDSpacing.compact.rawValue) {
            status
            commands
            HStack(alignment: .top, spacing: SDSpacing.standard.rawValue) {
                DeckEditorCanvas(editor: editor, openTile: open)
                    .disabled(usesSidebar && tile != nil)
                if usesSidebar, let tile {
                    inspector(tile).id(tile.id).frame(width: 340)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .disabled(operationInProgress)
        }
        .padding(SDSpacing.standard.rawValue)
        .sdScreen()
        .navigationTitle(editor.document.deck.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(localized("Close")) { close() }.disabled(operationInProgress)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(localized("Save Deck")) { save() }
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(!editor.isDirty || operationInProgress || tile != nil)
                    .accessibilityIdentifier("editor-save")
            }
        }
        .sheet(item: compactInspector) { draft in inspector(draft) }
        .sheet(isPresented: $showGrid) { DeckGridSettings(editor: editor) }
        .confirmationDialog(
            localized("Close with unsaved changes?"), isPresented: $showDiscard, titleVisibility: .visible
        ) {
            Button(localized("Keep Draft")) { finishDraft(keep: true) }
            Button(localized("Discard Changes"), role: .destructive) { finishDraft(keep: false) }
            Button(localized("Cancel"), role: .cancel) {}
        }
        .alert(localized("Recover Unsaved Deck?"), isPresented: recovering) {
            Button(localized("Recover Draft")) {
                if let recovery {
                    editor.restore(recovery)
                }
                recovery = nil
            }
            Button(localized("Discard Draft"), role: .destructive) { discardRecovery() }
        }
        .confirmationDialog(
            localized("Delete selected buttons?"), isPresented: $showBulkDelete, titleVisibility: .visible
        ) {
            Button(localized("Delete Buttons"), role: .destructive) { editor.delete(editor.selected) }
            Button(localized("Cancel"), role: .cancel) {}
        }
        .fileImporter(isPresented: $showImport, allowedContentTypes: [.softDeckDocument]) { result in
            importFile(result)
        }
        .fileExporter(
            isPresented: $showExport, document: exporter, contentType: .softDeckDocument,
            defaultFilename: "SoftDeck-Deck.softdeck"
        ) { result in
            exporter = nil
            if case .failure = result {
                editor.problem = localized("Could not export this deck.")
            }
        }
        .sheet(item: $imported) { preview in
            DeckImportConfirmation(document: preview.document) {
                imported = nil
                insert(preview.document)
            }
        }
        .task(id: editor.revision) {
            guard editor.revision > 0, recovery == nil, !operationInProgress else { return }
            let snapshot = editor.document
            let revision = editor.revision
            do {
                try await Task.sleep(for: .milliseconds(650))
                try await drafts.save(snapshot, replacing: editor.original, revision: revision)
            } catch is CancellationError {
                return
            } catch {
                editor.problem = localized("Could not save the recovery draft.")
            }
        }
    }

    private var usesSidebar: Bool {
        width == .regular && !textSize.isAccessibilitySize
    }

    private var compactInspector: Binding<TileDraft?> {
        Binding(get: { usesSidebar ? nil : tile }, set: {
            if !usesSidebar {
                tile = $0
            }
        })
    }

    private func inspector(_ draft: TileDraft) -> some View {
        let image = draft.original?.appearance.icon.flatMap { editor.document.images[$0.rawValue] }
        return DeckButtonInspector(
            draft: draft, image: image, profiles: library.profiles,
            owner: editor.original.deck.profileID, macros: library.macros.definitions,
            integrations: library.integrations.definitions, pluginChoices: library.plugins.choices, control: library.control,
            close: { tile = nil },
            apply: { button, data in editor.put(button, image: data) }
        )
    }

    @ViewBuilder private var status: some View {
        if let message = editor.problem ?? library.problem {
            SDBanner(message, tone: .warning, announces: true)
        }
        HStack {
            Text(localized(editor.preview ? "Preview · Actions inactive" : "Editing · Actions inactive"))
                .font(.footnote)
            Spacer()
            if editor.isDirty {
                Label(localized("Unsaved"), systemImage: "circle.fill").font(.caption)
            }
            if operationInProgress {
                ProgressView()
            }
        }
    }

    private var commands: some View {
        ViewThatFits(in: .horizontal) {
            HStack { history; tools }
            VStack(alignment: .leading) { history; tools }
        }
        .buttonStyle(.bordered)
        .disabled(operationInProgress || tile != nil)
    }

    private var history: some View {
        HStack {
            Button { editor.undo() } label: { Label(localized("Undo"), systemImage: "arrow.uturn.backward") }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(editor.undoHistory.isEmpty || editor.preview)
                .accessibilityIdentifier("editor-undo")
            Button { editor.redo() } label: { Label(localized("Redo"), systemImage: "arrow.uturn.forward") }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(editor.redoHistory.isEmpty || editor.preview)
                .accessibilityIdentifier("editor-redo")
        }
        .labelStyle(.iconOnly)
    }

    private var tools: some View {
        HStack {
            Button { showGrid = true } label: { Label(localized("Grid Settings"), systemImage: "grid") }
                .disabled(editor.preview)
                .accessibilityIdentifier("editor-grid-settings")
            Button {
                editor.toggleSelection()
                tile = nil
            } label: {
                Label(localized(editor.multiple ? "Finish Selection" : "Select Buttons"),
                      systemImage: editor.multiple ? "checkmark.circle.fill" : "checkmark.circle")
            }
            .disabled(editor.preview)
            Button {
                editor.togglePreview()
                tile = nil
            } label: {
                Label(localized(editor.preview ? "Return to Editing" : "Preview"),
                      systemImage: editor.preview ? "pencil" : "eye")
            }
            .accessibilityIdentifier("editor-preview")
            menu
        }
        .labelStyle(.iconOnly)
    }

    private var menu: some View {
        Menu {
            if !editor.selected.isEmpty, !editor.preview {
                Button(localized("Enable Selection")) { editor.setEnabled(true) }
                Button(localized("Disable Selection")) { editor.setEnabled(false) }
                Menu(localized("Tile Color")) {
                    Button(localized("Automatic")) { editor.setTint(nil) }
                    ForEach(SDBrandColor.allCases, id: \.self) { color in
                        Button(localized(String(describing: color).capitalized)) { editor.setTint(color.rawValue) }
                    }
                }
                Button(localized("Delete Buttons"), role: .destructive) { showBulkDelete = true }
            }
            Button(localized("Duplicate Deck")) { insert(editor.document) }
            Menu(localized("New Deck from Template")) {
                ForEach(DeckGridPreset.allCases) { preset in
                    Button(preset.title) { insertTemplate(preset) }
                }
            }
            Button(localized("Import Deck")) { showImport = true }
            Button(localized("Export Saved Deck")) { export(editor.original) }
            Button(localized("Export Draft")) { export(editor.document) }.disabled(!editor.isDirty)
        } label: {
            Label(localized("More"), systemImage: "ellipsis.circle")
        }
    }

    private var recovering: Binding<Bool> {
        Binding(get: { recovery != nil }, set: { _ in })
    }
}

private extension DeckEditorWorkspace {
    func open(_ position: GridPosition, _ button: DeckButton?) {
        guard !editor.preview else { return }
        if editor.multiple {
            if let button {
                editor.select(button.id)
            }
        } else {
            tile = TileDraft(deckID: editor.document.deck.id, position: position, button: button)
        }
    }

    private func close() {
        if editor.isDirty {
            showDiscard = true
        } else {
            dismiss()
        }
    }

    private func save() {
        operationInProgress = true
        Task {
            defer { operationInProgress = false }
            do {
                let next = try editor.finalized(now: Date())
                if await library.saveEditorDocument(next, replacing: editor.original) {
                    try? await drafts.finish(next.deck.id)
                    dismiss()
                }
            } catch {
                editor.problem = localized("Could not save this deck.")
            }
        }
    }

    private func finishDraft(keep: Bool) {
        operationInProgress = true
        Task {
            defer { operationInProgress = false }
            do {
                if keep {
                    try await drafts.save(editor.document, replacing: editor.original, revision: editor.revision)
                } else {
                    try await drafts.finish(editor.document.deck.id)
                }
                dismiss()
            } catch {
                editor.problem = localized("Could not update the recovery draft.")
            }
        }
    }

    private func discardRecovery() {
        recovery = nil
        Task { try? await drafts.remove(editor.document.deck.id) }
    }

    func insertTemplate(_ preset: DeckGridPreset) {
        let old = editor.original.deck
        do {
            let layout = try GridLayout(rows: preset.rows, columns: preset.columns)
            let deck = try Deck(id: old.id, profileID: old.profileID, name: localized("My Deck"), layout: layout,
                                createdAt: old.createdAt, updatedAt: old.updatedAt)
            try insert(DeckDocument(deck: deck, buttons: []))
        } catch {
            editor.problem = localized("Could not add this deck.")
        }
    }

    private func insert(_ document: DeckDocument) {
        operationInProgress = true
        Task {
            defer { operationInProgress = false }
            do {
                let clone = try DeckEditorModel.cloned(document, to: editor.original.deck.profileID, now: Date())
                if await library.insertEditorDocument(clone), !editor.isDirty {
                    dismiss()
                }
            } catch {
                editor.problem = localized("Could not add this deck.")
            }
        }
    }

    private func export(_ document: DeckDocument) {
        operationInProgress = true
        Task {
            defer { operationInProgress = false }
            do {
                exporter = try await DeckExport(data: drafts.export(document, allowing: Self.audioTypes))
                showExport = true
            } catch {
                editor.problem = localized("Could not export this deck.")
            }
        }
    }

    private func importFile(_ result: Result<URL, any Error>) {
        operationInProgress = true
        Task {
            defer { operationInProgress = false }
            do {
                let document = try await drafts.importFile(result.get(), allowing: Self.audioTypes)
                imported = DeckImportPreview(document: document)
            } catch {
                editor.problem = localized("The deck file is invalid, unsupported, or too large.")
            }
        }
    }
}
