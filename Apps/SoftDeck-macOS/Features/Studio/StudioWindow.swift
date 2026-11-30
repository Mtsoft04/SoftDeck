import AppKit
import SoftDeckCloud
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

struct StudioWindow: View {
    @Bindable var studio: StudioController
    let agent: AgentState
    @State private var nameDraft: StudioNameDraft?
    @State private var importOpen = false
    @State private var exportOpen = false
    @State private var export: StudioDeckFile?
    @State private var previewImport: DeckDocument?
    @State private var palette = false
    @State private var showCloud = false
    @State private var removal: StudioRemoval?

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            VStack(spacing: 0) {
                detail
                if let notice = studio.notice {
                    Text(notice).foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        .background(.thinMaterial)
                }
            }
            .navigationTitle("SoftDeck Studio")
        }
        .toolbar { toolbar }
        .confirmationDialog(
            agentText("Remove this workspace item?"), isPresented: removalOpen, presenting: removal
        ) { target in
            Button(agentText("Remove"), role: .destructive) { Task { await studio.remove(target) } }
        } message: { _ in
            Text(agentText("This removes the selected local item and its owned content."))
        }
        .task { await studio.load() }
        .task(id: studio.route) {
            if case let .deck(id) = studio.route {
                await studio.select(id)
            }
        }
        .sheet(item: $nameDraft) { current in
            StudioNameForm(draft: current) { value in
                switch current.kind {
                case .profile: await studio.createProfile(value, replacing: current.profile)
                case .deck, .folder:
                    await studio.createDeck(value, folder: current.kind == .folder, parent: current.parent)
                }
                nameDraft = nil
            }
        }
        .sheet(isPresented: $palette) { commands }
        .sheet(isPresented: $showCloud) {
            if let store = studio.store {
                CloudPanel(library: store, vault: CloudKeyVault(store: agent.securityStorage),
                           allowsDailyBackups: studio.allowsDailyBackups) { try? await studio.refresh() }
                    .frame(width: 550, height: 620)
            }
        }
        .fileImporter(isPresented: $importOpen, allowedContentTypes: [.studioDeck]) { result in
            Task { await read(result) }
        }
        .fileExporter(
            isPresented: $exportOpen, document: export, contentType: .studioDeck, defaultFilename: "SoftDeck"
        ) { result in
            if case .failure = result {
                studio.notice = agentText("Could not export this Deck.")
            }
        }
        .confirmationDialog(agentText("Import as a new Deck?"), isPresented: importConfirmation) {
            Button(agentText("Import Deck")) {
                if let previewImport {
                    Task { await studio.importDeck(previewImport) }
                }
            }
        } message: {
            Text(previewImport?.deck.name ?? "")
            Text(agentText("Imported actions require local configuration."))
        }
    }

    private var sidebar: some View {
        List(selection: $studio.route) {
            Label(agentText("Workspace"), systemImage: "rectangle.grid.2x2").tag(StudioRoute.overview)
            ForEach(studio.workspace, id: \.profile.id) { entry in
                Section(entry.profile.name) {
                    ForEach(entry.decks) { deck in
                        let folder = entry.folders.first { $0.deckID == deck.id }
                        Label(deck.name, systemImage: folder == nil ? "square.grid.3x3" : "folder")
                            .padding(.leading, folder?.parentID == nil ? 0 : 12)
                            .tag(StudioRoute.deck(deck.id))
                            .accessibilityIdentifier("studio-deck-\(deck.name)")
                            .contextMenu {
                                if let folder, folder.profileID == studio.profile {
                                    Button(agentText("New Child Folder")) {
                                        nameDraft = StudioNameDraft(kind: .folder, parent: folder.id)
                                    }
                                }
                                Button(agentText("Remove"), role: .destructive) {
                                    removal = folder.map(StudioRemoval.folder) ?? .deck(deck.id)
                                }
                            }
                    }
                }
            }
            Section(agentText("Configuration")) {
                Label(agentText("Macros"), systemImage: "point.bottomleft.forward.to.point.topright.scurvepath")
                    .tag(StudioRoute.macros)
                Label(agentText("Integrations & AI"), systemImage: "globe").tag(StudioRoute.integrations)
                Label(agentText("Plugins"), systemImage: "puzzlepiece.extension").tag(StudioRoute.plugins)
                Label(agentText("Resource Library"), systemImage: "books.vertical").tag(StudioRoute.resources)
                Label(agentText("Assets"), systemImage: "photo.on.rectangle").tag(StudioRoute.assets)
                Label(agentText("Devices"), systemImage: "iphone").tag(StudioRoute.devices)
                Label(agentText("Revision History"), systemImage: "clock.arrow.circlepath").tag(StudioRoute.history)
            }
        }
        .navigationSplitViewColumnWidth(min: 190, ideal: 235, max: 310)
    }

    @ViewBuilder
    private var detail: some View {
        if studio.loading {
            ProgressView()
        } else if studio.store == nil {
            Button(agentText("Retry")) { Task { await studio.load() } }
        } else {
            switch studio.route ?? .overview {
            case .overview: overview
            case .deck:
                if let editor = studio.editor {
                    StudioDeckPane(studio: studio, editor: editor, agent: agent).id(editor.document.deck.id)
                } else {
                    ProgressView()
                }
            case .macros: StudioMacros(studio: studio, agent: agent)
            case .integrations: StudioIntegrations(studio: studio)
            case .plugins: StudioPlugins(studio: studio)
            case .assets: StudioAssets(studio: studio)
            case .devices: StudioDevices(studio: studio, agent: agent)
            case .resources: StudioResources(agent: agent)
            case .history: StudioHistory(studio: studio)
            }
        }
    }

    private var overview: some View {
        Form {
            Section(agentText("Workspace")) {
                Picker(agentText("Active Profile"), selection: $studio.profile) {
                    Text(agentText("No Profile")).tag(ProfileID?.none)
                    ForEach(studio.workspace, id: \.profile.id) { value in
                        Text(value.profile.name).tag(Optional(value.profile.id))
                    }
                }
                if studio.workspace.isEmpty {
                    Button(agentText("New Profile")) { nameDraft = StudioNameDraft(kind: .profile) }
                        .accessibilityIdentifier("studio-empty-new-profile")
                } else {
                    Button(agentText("New Deck")) { nameDraft = StudioNameDraft(kind: .deck) }
                        .accessibilityIdentifier("studio-overview-new-deck")
                        .disabled(studio.profile == nil)
                }
                if let chosen = studio.workspace.first(where: { $0.profile.id == studio.profile }) {
                    Button(agentText("Rename Profile")) {
                        nameDraft = StudioNameDraft(kind: .profile, profile: chosen.profile)
                    }
                    Button(agentText("Remove Profile"), role: .destructive) { removal = .profile(chosen.profile.id) }
                    LabeledContent(agentText("Decks"), value: chosen.decks.count.formatted())
                    LabeledContent(agentText("Folders"), value: chosen.folders.count.formatted())
                }
            }
        }
        .formStyle(.grouped)
    }

    private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Menu {
                Button(agentText("New Profile")) { nameDraft = StudioNameDraft(kind: .profile) }
                    .accessibilityIdentifier("studio-new-profile")
                Button(agentText("New Deck")) { nameDraft = StudioNameDraft(kind: .deck) }
                    .accessibilityIdentifier("studio-new-deck")
                    .disabled(studio.profile == nil)
                Button(agentText("New Folder")) { nameDraft = StudioNameDraft(kind: .folder) }
                    .disabled(studio.profile == nil)
            } label: { Label(agentText("Add"), systemImage: "plus") }
                .accessibilityIdentifier("studio-add")
            Menu {
                Button(agentText("Import Deck")) { importOpen = true }.disabled(studio.profile == nil)
                Button(agentText("Cloud & Backup")) { showCloud = true }
                    .disabled(studio.store == nil)
                Button(agentText("Export Deck")) { prepareExport() }.disabled(studio.editor == nil)
                Button(agentText("Command Palette")) { palette = true }.keyboardShortcut("k", modifiers: [.command])
            } label: { Label(agentText("Actions"), systemImage: "ellipsis.circle") }
                .accessibilityIdentifier("studio-actions")
        }
    }

    private var commands: some View {
        StudioPalette(studio: studio)
    }

    private var removalOpen: Binding<Bool> {
        Binding(get: { removal != nil }, set: {
            if !$0 {
                removal = nil
            }
        })
    }

    private var importConfirmation: Binding<Bool> {
        Binding(get: { previewImport != nil }, set: {
            if !$0 {
                previewImport = nil
            }
        })
    }

    private func read(_ result: Result<URL, any Error>) async {
        do {
            previewImport = try await StudioFileReader().read(result.get())
        } catch { studio.notice = agentText("Could not import this Deck.") }
    }

    private func prepareExport() {
        guard let editor = studio.editor else { return }
        do {
            export = try StudioDeckFile(bytes: editor.document.exported(allowing: []))
            exportOpen = true
        } catch { studio.notice = agentText("Could not export this Deck.") }
    }
}

struct StudioNameDraft: Identifiable {
    enum Kind { case profile, deck, folder }
    let id = UUID()
    let kind: Kind
    var profile: Profile?
    var parent: FolderID?

    var title: String {
        switch kind {
        case .profile: profile == nil ? "New Profile" : "Rename Profile"
        case .deck: "New Deck"
        case .folder: "New Folder"
        }
    }
}

struct StudioNameForm: View {
    let draft: StudioNameDraft
    let save: (String) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(agentText(draft.title)).font(.headline)
            TextField(agentText("Name"), text: $name).accessibilityIdentifier("studio-name")
            HStack {
                Spacer()
                Button(agentText("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(agentText("Create")) { Task { await save(name) } }
                    .keyboardShortcut(.defaultAction).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("studio-create")
            }
        }
        .padding(22).frame(width: 340)
        .onAppear { name = draft.profile?.name ?? "" }
    }
}

struct StudioPalette: View {
    let studio: StudioController
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private let destinations: [(String, StudioRoute)] = [
        ("Workspace", .overview), ("Macros", .macros), ("Integrations & AI", .integrations),
        ("Plugins", .plugins), ("Assets", .assets), ("Devices", .devices), ("Revision History", .history),
    ]

    var body: some View {
        VStack {
            TextField(agentText("Find a command or Deck"), text: $query)
                .textFieldStyle(.roundedBorder).padding(12)
            List {
                ForEach(destinations.filter { matches($0.0) }, id: \.0) { label, route in
                    Button(agentText(label)) { show(route) }.buttonStyle(.plain)
                }
                ForEach(studio.workspace.flatMap(\.decks).filter { matches($0.name) }) { deck in
                    Button(deck.name) { show(.deck(deck.id)) }.buttonStyle(.plain)
                }
            }
        }
        .frame(width: 390, height: 340)
    }

    private func matches(_ label: String) -> Bool {
        query.isEmpty || agentText(label).localizedCaseInsensitiveContains(query)
    }

    private func show(_ route: StudioRoute) {
        studio.route = route
        dismiss()
    }
}

extension UTType {
    static let studioDeck = UTType(importedAs: "com.softmanh.softdeck.deck", conformingTo: .json)
}

struct StudioDeckFile: FileDocument {
    static let readableContentTypes = [UTType.studioDeck]
    let bytes: Data

    init(bytes: Data) {
        self.bytes = bytes
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents, bytes.count <= DeckDocument.byteLimit else {
            throw DeckDocumentError.exceedsLimit
        }
        self.bytes = bytes
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

actor StudioFileReader {
    func read(_ url: URL) throws -> DeckDocument {
        let access = url.startAccessingSecurityScopedResource()
        defer {
            if access {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try EditorFiles.read(url, limit: DeckDocument.byteLimit)
        return try DeckDocument.importing(data, allowing: [])
    }

    func image(_ url: URL) throws -> Data {
        let access = url.startAccessingSecurityScopedResource()
        defer {
            if access {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try EditorFiles.read(url, limit: 25 * 1024 * 1024)
        return try EditorFiles.thumbnail(data)
    }
}

private struct StudioResources: View {
    let agent: AgentState
    @State private var query = ""
    @State private var website = ""
    @State private var filter: ResourceKind?
    @State private var problem: String?
    @State private var editing: DesktopResource?
    @State private var name = ""
    @State private var relinking: DesktopResource?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField(agentText("Search Resources"), text: $query)
                Picker(agentText("Resource Type"), selection: $filter) {
                    Text(agentText("All Resources")).tag(ResourceKind?.none)
                    ForEach(ResourceKind.allCases, id: \.self) { kind in
                        Text(agentText(kind.rawValue.capitalized)).tag(Optional(kind))
                    }
                }
                Button(agentText("Add Resources")) { choose(relink: nil) }
                    .disabled(agent.identity == nil)
            }
            HStack {
                TextField(agentText("Website URL"), text: $website)
                Button(agentText("Add Website")) { addWebsite() }
                    .disabled(website.isEmpty || agent.identity == nil)
            }
            List {
                if !agent.registry.catalog.applications.isEmpty, filter == nil || filter == .application {
                    Section(agentText("Installed Applications")) {
                        ForEach(agent.registry.catalog.search(query)) { app in
                            HStack {
                                Image(nsImage: agent.icons.icon(for: app.url)).resizable().frame(width: 22, height: 22)
                                Text(app.name)
                                Spacer()
                                Button(agentText("Register")) { register([app.url]) }
                            }
                        }
                    }
                }
                Section(agentText("Registered Resources")) {
                    ForEach(entries) { resource in
                        HStack {
                            Image(systemName: resource.icon)
                            VStack(alignment: .leading) {
                                Text(resource.name)
                                if let status = agent.desktopResources.statuses[resource.id] {
                                    Text(agentText(status)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Toggle(agentText("Allow remote opening"), isOn: Binding(
                                get: { resource.shared },
                                set: { shared in perform { try agent.desktopResources.update(resource,
                                                                                            name: resource.name,
                                                                                            shared: shared) } }
                            ))
                            Button(agentText("Validate")) { agent.desktopResources.validate(resource) }
                        }
                        .draggable("softdeck-resource:" + resource.id.rawValue.uuidString)
                        .contextMenu {
                            Button(agentText("Rename")) { name = resource.name; editing = resource }
                            Button(agentText("Relink")) { choose(relink: resource) }
                            Button(agentText("Remove"), role: .destructive) {
                                perform { try agent.desktopResources.remove([resource.id]) }
                            }
                        }
                    }
                }
            }
            if agent.desktopResources.persistenceFailed || problem != nil {
                Text(problem ?? agentText("Could not read the resource registry.")).foregroundStyle(.orange)
            }
        }
        .padding(12)
        .alert(agentText("Rename Resource"), isPresented: Binding(
            get: { editing != nil }, set: { if !$0 { editing = nil } }
        ), presenting: editing) { resource in
            TextField(agentText("Resource Name"), text: $name)
            Button(agentText("Save")) {
                perform { try agent.desktopResources.update(resource, name: name, shared: resource.shared) }
            }
            Button(agentText("Cancel"), role: .cancel) {}
        }
    }

    private var entries: [DesktopResource] {
        agent.desktopResources.entries.filter {
            $0.agentID == agent.identity?.device.id && (filter == nil || $0.kind == filter)
                && (query.isEmpty || $0.name.localizedStandardContains(query))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func perform(_ operation: () throws -> Void) {
        do { try operation(); problem = nil }
        catch { problem = agentText((error as? ControlFailure)?.rawValue ?? "Could not update this resource.") }
    }

    private func addWebsite() {
        perform {
            guard let id = agent.identity?.device.id,
                  let url = URL(string: website.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw ControlFailure.resourceUnsupported
            }
            _ = try agent.desktopResources.register([url], owner: id)
            website = ""
        }
    }

    private func register(_ urls: [URL]) {
        perform {
            guard let id = agent.identity?.device.id else { throw ControlFailure.unauthorized }
            _ = try agent.desktopResources.register(urls, owner: id)
        }
    }

    private func choose(relink: DesktopResource?) {
        if relink?.kind == .website {
            relinking = relink
            if let relinking, let url = URL(string: website), !website.isEmpty {
                perform { try agent.desktopResources.relink(relinking, to: url) }
                self.relinking = nil
            } else {
                problem = agentText("Enter the replacement website URL first.")
            }
            return
        }
        let picker = NSOpenPanel()
        picker.canChooseFiles = true
        picker.canChooseDirectories = true
        picker.allowsMultipleSelection = relink == nil
        picker.resolvesAliases = false
        picker.begin { result in
            guard result == .OK else { return }
            if let relink, let url = picker.urls.first {
                perform { try agent.desktopResources.relink(relink, to: url) }
            } else {
                register(picker.urls)
            }
        }
    }
}
