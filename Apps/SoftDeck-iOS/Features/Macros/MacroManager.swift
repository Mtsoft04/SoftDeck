import SoftDeckCore
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

struct MacroManager: View {
    private struct Edit: Identifiable {
        let id = UUID()
        let original: MacroDefinition?
    }

    @Environment(\.dismiss) private var dismiss
    let library: LibraryModel
    @State private var query = ""
    @State private var favorites = false
    @State private var edit: Edit?
    @State private var deletion: MacroDefinition?
    @State private var live: MacroDefinition?
    @State private var preview: MacroDefinition?
    @State private var planSummary: String?
    @State private var importFile = false
    @State private var exportFile = false
    @State private var document: MacroFile?
    @State private var history = false

    private var controller: MacroController {
        library.macros
    }

    var body: some View {
        NavigationStack {
            managedList
                .navigationTitle(localized("Macros"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(localized("Done")) { dismiss() } }
                    ToolbarItem(placement: .primaryAction) { menu }
                }
        }
        .task { await reload() }
    }

    private var managedList: some View {
        importedList
            .sheet(item: $edit) { item in MacroEditor(library: library, original: item.original) }
            .integrationMacroReview(library.integrations)
            .sheet(isPresented: $history) { MacroHistoryView(controller: controller) }
            .sheet(item: $preview) { item in importPreview(item) }
            .confirmationDialog(localized("Delete Macro?"), isPresented: isDeleting, presenting: deletion) { macro in
                Button(localized("Delete"), role: .destructive) { Task { await delete(macro) } }
            } message: { macro in
                Text(localized("This macro is assigned to %lld buttons.", references(macro).count))
            }
            .confirmationDialog(localized("Run Macro?"), isPresented: isRunning, presenting: live) { macro in
                Button(localized("Run Macro")) { Task { _ = await controller.enqueue(macro.id, library: library) } }
            } message: { _ in
                Text(localized("This run may change the active Deck or adjust the Mac’s audio."))
            }
            .alert(localized("Execution Plan"), isPresented: showsSummary) {
                Button(localized("OK"), role: .cancel) {}
            } message: {
                Text(planSummary ?? "")
            }
    }

    private var importedList: some View {
        listContent
            .fileImporter(isPresented: $importFile, allowedContentTypes: [.softDeckMacro]) { result in
                Task { await read(result) }
            }
            .fileExporter(
                isPresented: $exportFile, document: document, contentType: .softDeckMacro,
                defaultFilename: "Macro.softdeckmacro"
            ) { result in
                if case .failure = result {
                    controller.problem = localized("Could not export this macro.")
                }
                document = nil
            }
    }

    private var listContent: some View {
        List {
            MacroMonitor(controller: controller)
            if let problem = controller.problem {
                SDBanner(problem, tone: .error)
            }
            Toggle(localized("Favorites"), isOn: $favorites)
            if visible.isEmpty {
                ContentUnavailableView(localized("No macros"), systemImage: "bolt.square")
            }
            ForEach(visible) { macro in
                macroRow(macro)
            }
            Button(localized("New Macro")) { edit = Edit(original: nil) }
                .accessibilityIdentifier("macro-create")
        }
        .searchable(text: $query)
        .sdScreen()
    }

    private var visible: [MacroDefinition] {
        controller.definitions.filter {
            (!favorites || $0.metadata.favorite) && (query.isEmpty
                || $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil)
        }
    }

    private var menu: some View {
        Menu {
            Button(localized("Execution History")) { history = true }
            Button(localized("Import Macro")) { importFile = true }
            Button(localized("New from Template")) { Task { await addTemplate() } }
        } label: { Label(localized("More"), systemImage: "ellipsis.circle") }
    }

    private func macroRow(_ macro: MacroDefinition) -> some View {
        HStack {
            Button {
                edit = Edit(original: macro)
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Label(macro.name, systemImage: macro.metadata.symbol ?? "bolt.square")
                    Text(localized("%lld steps · %lld buttons", macro.steps.count, references(macro).count))
                        .font(.caption).foregroundStyle(.secondary)
                    if let latest = latestRun(macro.id) {
                        Text(localized("macro.status.\(latest.status.rawValue)")).font(.caption)
                    }
                }
            }
            .buttonStyle(.borderless)
            Spacer()
            macroOptions(macro)
        }
    }

    private func latestRun(_ id: MacroID) -> MacroRunRecord? {
        controller.history.first { $0.macroID == id && $0.status.isTerminal }
    }

    private func macroOptions(_ macro: MacroDefinition) -> some View {
        Menu {
            Button(localized("Run Macro")) { live = macro }.disabled(!macro.metadata.enabled)
            Button(localized("Dry Run")) {
                Task { _ = await controller.enqueue(macro.id, library: library, simulation: true) }
            }.disabled(!macro.metadata.enabled)
            Button(localized("Inspect Plan")) { Task { await inspect(macro) } }
            Button(localized("Duplicate Macro")) { Task { await duplicate(macro) } }
            Button(localized("Export Macro")) { Task { await export(macro) } }
            Button(localized("Delete Macro"), role: .destructive) { deletion = macro }
        } label: {
            Label(localized("Manage Macro"), systemImage: "ellipsis.circle").labelStyle(.iconOnly)
        }
    }

    private var isDeleting: Binding<Bool> {
        Binding(get: { deletion != nil }, set: {
            if !$0 {
                deletion = nil
            }
        })
    }

    private var isRunning: Binding<Bool> {
        Binding(get: { live != nil }, set: {
            if !$0 {
                live = nil
            }
        })
    }

    private var showsSummary: Binding<Bool> {
        Binding(get: { planSummary != nil }, set: {
            if !$0 {
                planSummary = nil
            }
        })
    }
}

private extension MacroManager {
    func reload() async {
        do {
            try await controller.refresh()
        } catch {
            controller.problem = localized("Could not load macros.")
        }
    }

    func references(_ macro: MacroDefinition) -> [DeckButton] {
        library.profiles.flatMap(\.buttons).filter { button in
            button.bindings.contains { MacroID(binding: $0) == macro.id }
        }
    }

    func inspect(_ macro: MacroDefinition) async {
        do {
            let plan = try await controller.compile(macro.id)
            let dependencies = plan.definitions.count - 1
            let detail = localized("Revision %lld · %lld dependencies", plan.root.metadata.revision, dependencies)
            let target = localized(plan.hasRemoteActions ? "Requires an authenticated Mac" : "Runs locally")
            planSummary = "\(detail)\n\(target)"
        } catch {
            planSummary = localized("This macro has an invalid step, disabled dependency, or unsupported action.")
        }
    }

    func delete(_ macro: MacroDefinition) async {
        do {
            try await library.store.deleteMacro(id: macro.id)
            try await library.reload()
            await reload()
        } catch {
            controller.problem = localized("Remove other macro references or wait for the current run before deleting.")
        }
    }

    func duplicate(_ macro: MacroDefinition) async {
        do {
            let name = String(macro.name.prefix(25)) + " " + localized("Copy")
            let copy = try MacroInterchange.duplicate(macro, name: name)
            try await library.store.saveMacroDraft(copy, expectedRevision: nil)
            await reload()
        } catch {
            controller.problem = localized("Could not copy this macro.")
        }
    }

    func addTemplate() async {
        do {
            let note = MacroStep.notify(localized("Focus session started"))
            let macro = try MacroDefinition(
                id: MacroID(), name: localized("Focus Mode"),
                steps: [.identified(id: MacroStepID(), enabled: true, step: note)],
                executionPolicy: ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(60))),
                failurePolicy: .stopOnFailure
            )
            try await library.store.saveMacroDraft(macro, expectedRevision: nil)
            await reload()
        } catch {
            controller.problem = localized("Could not create this macro.")
        }
    }

    func read(_ result: Result<URL, any Error>) async {
        do {
            preview = try await MacroFileReader().read(result.get())
        } catch {
            controller.problem = localized("This macro file is invalid or contains unsupported steps.")
        }
    }

    func export(_ macro: MacroDefinition) async {
        do {
            document = try await MacroFileReader().export(macro)
            exportFile = true
        } catch {
            controller.problem = localized("Only self-contained macros with portable actions can be exported.")
        }
    }

    func importPreview(_ macro: MacroDefinition) -> some View {
        NavigationStack {
            List {
                LabeledContent(localized("Macro Steps"), value: macro.steps.count.formatted())
                Text(localized("Imported macros are disabled until you review and enable them."))
            }
            .navigationTitle(macro.name)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { preview = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Import")) {
                        preview = nil
                        Task {
                            do {
                                try await library.store.saveMacroDraft(macro, expectedRevision: nil)
                                await reload()
                            } catch {
                                controller.problem = localized("Could not save this macro.")
                            }
                        }
                    }
                }
            }
        }
    }
}

struct MacroMonitor: View {
    let controller: MacroController

    var body: some View {
        if let current = controller.current {
            Section(localized(controller.currentIsSimulation ? "Dry Run" : "Execution Monitor")) {
                if let name = controller.name {
                    Text(name).font(.headline)
                }
                if let target = controller.targetName {
                    LabeledContent(localized("Agent"), value: target)
                }
                LabeledContent(localized("Status"), value: localized("macro.status.\(current.run.status.rawValue)"))
                    .accessibilityIdentifier("macro-run-status")
                Text(localized("%lld completed · %lld failed · %lld skipped",
                               current.run.completed, current.run.failed, current.run.skipped))
                if let notification = controller.notification {
                    Text(notification)
                }
                if !current.run.status.isTerminal {
                    Button(localized("Cancel Macro"), role: .destructive) { controller.cancel(current.run.id) }
                }
                ForEach(controller.pending) { job in
                    LabeledContent(job.plan.root.name) {
                        Button(localized("Cancel")) { controller.cancel(job.id) }
                    }
                }
            }
        }
    }
}

private struct MacroHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    let controller: MacroController

    var body: some View {
        NavigationStack {
            List(controller.history) { record in
                VStack(alignment: .leading) {
                    Text(controller.definitions.first { $0.id == record.macroID }?.name ?? localized("Deleted Macro"))
                    Text(localized("macro.status.\(record.status.rawValue)")).font(.caption)
                    Text(record.startedAt, style: .date).foregroundStyle(.secondary)
                    Text(localized("%lld completed · %lld failed · %lld skipped",
                                   record.completed, record.failed, record.skipped)).font(.caption)
                }
            }
            .navigationTitle(localized("Execution History"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(localized("Done")) { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button(localized("Clear History")) { confirm = true } }
            }
            .confirmationDialog(localized("Clear Macro History?"), isPresented: $confirm) {
                Button(localized("Clear History"), role: .destructive) {
                    Task {
                        do {
                            try await controller.store.clearMacroHistory()
                            try await controller.refresh()
                        } catch {
                            controller.problem = localized("Could not save macro history.")
                        }
                    }
                }
            }
        }
    }
}

private extension UTType {
    static let softDeckMacro = UTType(exportedAs: "com.softmanh.softdeck.macro", conformingTo: .json)
}

private struct MacroFile: FileDocument {
    static let readableContentTypes: [UTType] = [.softDeckMacro]
    let bytes: Data

    init(bytes: Data) {
        self.bytes = bytes
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents, bytes.count <= MacroInterchange.byteLimit
        else { throw DomainError.invalidMacro }
        self.bytes = bytes
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

private actor MacroFileReader {
    func read(_ url: URL) throws -> MacroDefinition {
        let access = url.startAccessingSecurityScopedResource()
        defer {
            if access {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let bytes = try EditorFiles.read(url, limit: MacroInterchange.byteLimit)
        return try MacroInterchange.preview(bytes, allows: MacroController.isPortable)
    }

    func export(_ macro: MacroDefinition) throws -> MacroFile {
        try MacroFile(bytes: MacroInterchange.export(macro, allows: MacroController.isPortable))
    }
}
