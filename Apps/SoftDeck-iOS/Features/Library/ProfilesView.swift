import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

struct ProfilesView: View {
    let model: LibraryModel
    let navigation: AppNavigation
    var detailID: ProfileID?
    @State private var search = ""
    @State private var filter = ProfileFilter.all
    @State private var showImport = false
    @State private var imported: ProfileImport?
    @State private var showSwitching = false
    @State private var failure: String?

    var body: some View {
        if let detailID {
            if let entry = model.profiles.first(where: { $0.id == detailID }) {
                ProfileDetailView(model: model, navigation: navigation, entry: entry, export: exportProfile)
            } else {
                SDEmptyState(localized("Profile unavailable"),
                             message: localized("Return to Profiles to select or create another one."))
                    .sdScreen()
            }
        } else {
            list
        }
    }

    private var visibleProfiles: [ProfileSummary] {
        switch filter {
        case .all: model.profiles
        case .favorites: model.profiles.filter { model.workspace.profiles[$0.id]?.favorite == true }
        case .recent: model.workspace.recent.compactMap { id in model.profiles.first { $0.id == id } }
        }
    }

    private var list: some View {
        importableList
            .sheet(item: $imported) { item in importPreview(item.document) }
            .sheet(isPresented: $showSwitching) { ProfileSwitchingView(model: model) }
    }

    private var importableList: some View {
        let formats: [UTType] = [.softDeckProfile]
        return listContent.fileImporter(isPresented: $showImport, allowedContentTypes: formats) { result in
            loadProfile(result)
        }
    }

    private var listContent: some View {
        List {
            banner
            filterPicker
            results
            listActions
        }
        .sdScreen()
        .searchable(text: $search)
        .navigationTitle(localized("Profiles"))
    }

    @ViewBuilder private var banner: some View {
        if let message = failure ?? model.problem {
            SDBanner(localized("Could not save"), message: message, tone: .error)
        }
    }

    private var filterPicker: some View {
        Picker(localized("Show Profiles"), selection: $filter) {
            ForEach(ProfileFilter.allCases, id: \.self) { value in Text(localized(value.rawValue)).tag(value) }
        }
        .pickerStyle(.segmented)
    }

    @ViewBuilder private var results: some View {
        if search.isEmpty {
            ForEach(visibleProfiles) { entry in
                NavigationLink(value: AppRoute.profileDetail(entry.id)) {
                    ProfileListRow(model: model, entry: entry)
                }
                .contextMenu { reorderActions(entry.id) }
            }
            if visibleProfiles.isEmpty {
                ContentUnavailableView(localized("No profiles"), systemImage: "square.stack")
            }
        } else {
            WorkspaceSearch(model: model, navigation: navigation, entries: visibleProfiles, query: search)
        }
    }

    private var listActions: some View {
        Section {
            Button(localized("New Profile")) { navigation.present(.profile(nil)) }
                .accessibilityIdentifier("profile-create")
                .disabled(model.busy)
            profileMenu
        }
    }

    @ViewBuilder private func reorderActions(_ id: ProfileID) -> some View {
        if filter == .all {
            Button(localized("Move Up")) { moveProfile(id, by: -1) }
            Button(localized("Move Down")) { moveProfile(id, by: 1) }
        }
    }

    private var profileMenu: some View {
        Menu {
            Button(localized("Import Profile")) { showImport = true }
            Button(localized("Profile Switching")) { showSwitching = true }
            Menu(localized("New Profile from Template")) {
                ForEach(ProfileTemplate.allCases) { template in
                    Button(localized(template.rawValue)) { Task { await createTemplate(template) } }
                }
            }
        } label: { Label(localized("More"), systemImage: "ellipsis.circle") }
    }

    private func moveProfile(_ id: ProfileID, by offset: Int) {
        var order = model.profiles.map(\.id)
        guard let index = order.firstIndex(of: id), order.indices.contains(index + offset) else { return }
        order.swapAt(index, index + offset)
        Task { await model.reorderProfiles(order) }
    }

    private func importPreview(_ document: ProfileDocument) -> some View {
        NavigationStack {
            List {
                LabeledContent(localized("Decks"), value: document.decks.count.formatted())
                LabeledContent(localized("Folders"), value: document.folders.count.formatted())
                ForEach(document.decks, id: \.deck.id) { Text($0.deck.name) }
            }
            .navigationTitle(document.profile.name)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { imported = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Import as New Profile")) {
                        imported = nil
                        Task { await model.addProfileCopy(document, name: document.profile.name) }
                    }
                }
            }
        }
    }

    private func loadProfile(_ result: Result<URL, any Error>) {
        Task {
            do {
                imported = try await ProfileImport(document: ProfileFileReader().read(result.get()))
                failure = nil
            } catch is CancellationError {
                return
            } catch {
                failure = localized("The profile file is invalid or too large.")
            }
        }
    }

    private func exportProfile(_ id: ProfileID) async throws -> ProfileFile {
        let document = try await model.profileDocument(id)
        return try await ProfileFileReader().export(document)
    }

    private func createTemplate(_ template: ProfileTemplate) async {
        do {
            try await model.createTemplate(template)
        } catch {
            failure = localized("Could not create profile.")
        }
    }
}

private enum ProfileFilter: String, CaseIterable {
    case all = "All Profiles", favorites = "Favorites", recent = "Recent Profiles"
}

private struct ProfileDetailView: View {
    let model: LibraryModel
    let navigation: AppNavigation
    let entry: ProfileSummary
    let export: (ProfileID) async throws -> ProfileFile
    @State private var confirmDelete = false
    @State private var deleteDeck: Deck?
    @State private var folderEditor: FolderEdit?
    @State private var pendingFolder: Folder?
    @State private var exportFile: ProfileFile?
    @State private var exporting = false
    @State private var failedExport = false

    var body: some View {
        confirmations
            .sheet(item: $folderEditor) { value in FolderEditor(model: model, entry: entry, edit: value) }
            .fileExporter(
                isPresented: $exporting, document: exportFile,
                contentType: .softDeckProfile, defaultFilename: "Profile.softdeckprofile"
            ) {
                if case .failure = $0 {
                    failedExport = true
                }
                exportFile = nil
            }
            .alert(localized("Could not export this profile."), isPresented: $failedExport) {}
    }

    private var confirmations: some View {
        profileConfirmation
            .alert(localized("Delete Deck?"), isPresented: hasDeck, presenting: deleteDeck) { deck in
                Button(localized("Delete Deck"), role: .destructive) { Task { await model.removeDeck(deck.id) } }
            }
            .confirmationDialog(
                localized("Delete Folder?"), isPresented: hasFolder, presenting: pendingFolder
            ) { folder in
                Button(localized("Delete Folder and Subfolders"), role: .destructive) {
                    Task { await model.deleteFolder(folder.id, subtree: true) }
                }
                Button(localized("Move Children to Parent"), role: .destructive) {
                    Task { await model.deleteFolder(folder.id, subtree: false) }
                }
            } message: { folder in
                Text(localized("This removes the folder’s deck and its shortcuts. Direct subfolders: %lld.",
                               entry.folders.filter { $0.parentID == folder.id }.count))
            }
    }

    private var profileConfirmation: some View {
        form
            .confirmationDialog(
                localized("Delete this profile?"), isPresented: $confirmDelete, titleVisibility: .visible
            ) {
                Button(localized("Delete Profile and Decks"), role: .destructive) {
                    Task { await model.deleteProfile(id: entry.id) }
                }
            } message: {
                Text(localized("This permanently removes its %lld decks and %lld buttons.",
                               entry.decks.count, entry.buttonCount))
            }
    }

    private var form: some View {
        Form {
            Section {
                ProfileListRow(model: model, entry: entry)
                if !entry.profile.description.isEmpty {
                    Text(entry.profile.description)
                }
                profileActions
            }
            Section(localized("Decks")) {
                ForEach(entry.decks.filter { deck in !entry.folders.contains { $0.deckID == deck.id } }) { deck in
                    deckRow(deck)
                }
                Button(localized("Create Deck")) {
                    Task {
                        if let id = await model.createDeck(profile: entry.id) {
                            navigation.present(.deckEditor(id))
                        }
                    }
                }
            }
            Section(localized("Folders")) {
                folderRows
                Button(localized("Create Folder")) { folderEditor = FolderEdit(folder: nil, parent: nil) }
            }
            if let message = model.problem {
                SDBanner(localized("Could not save"), message: message, tone: .error)
            }
        }
        .sdScreen()
        .navigationTitle(entry.profile.name)
    }

    private var hasDeck: Binding<Bool> {
        Binding(get: { deleteDeck != nil }, set: {
            if !$0 {
                deleteDeck = nil
            }
        })
    }

    private var hasFolder: Binding<Bool> {
        Binding(get: { pendingFolder != nil }, set: {
            if !$0 {
                pendingFolder = nil
            }
        })
    }

    private var profileActions: some View {
        let options = model.workspace.profiles[entry.id, default: .init()]
        let id = entry.id
        return Group {
            Button(localized("Set Active Profile")) { Task { await model.select(profile: id) } }
                .accessibilityIdentifier("profile-activate")
                .disabled(model.settings.activeProfileID == id || options.disabled || model.busy)
            Button(localized("Rename Profile")) { navigation.present(.profile(entry.profile)) }
                .accessibilityIdentifier("profile-rename").disabled(model.busy)
            Menu(localized("Manage Profile")) {
                Button(localized(options.favorite ? "Remove Favorite" : "Add Favorite")) {
                    Task { await model.updateWorkspace { $0.profiles[id, default: .init()].favorite.toggle() } }
                }
                Button(localized(options.disabled ? "Enable Profile" : "Disable Profile")) {
                    Task { await model.updateWorkspace { $0.profiles[id, default: .init()].disabled.toggle() } }
                }
                Button(localized("Set Default Profile")) {
                    Task { await model.updateWorkspace { $0.defaultProfile = id } }
                }.disabled(options.disabled)
                Button(localized("Duplicate Profile")) { Task { await model.duplicateProfile(id) } }
                Button(localized("Export Profile")) { Task { await exportSelected() } }
            }
            Button(localized("Delete Profile"), role: .destructive) { confirmDelete = true }
                .accessibilityIdentifier("profile-delete").disabled(model.busy)
        }
    }

    private func deckRow(_ deck: Deck) -> some View {
        HStack {
            Button { navigation.present(.deckEditor(deck.id)) } label: {
                Label(deck.name, systemImage: "square.grid.2x2")
            }
            .buttonStyle(.borderless)
            Spacer()
            Menu {
                Button(localized("Set Root Deck")) {
                    Task {
                        await model.updateWorkspace { $0.profiles[deck.profileID, default: .init()].rootDeck = deck.id }
                    }
                }
                Button(localized("Set Default Deck")) {
                    Task {
                        await model.updateWorkspace {
                            $0.profiles[deck.profileID, default: .init()].defaultDeck = deck.id
                        }
                    }
                }
                Menu(localized("Move to Profile")) {
                    ForEach(model.profiles.filter { $0.id != entry.id }) { target in
                        Button(target.profile.name) { Task { await model.moveDeck(deck.id, to: target.id) } }
                    }
                }
                Button(localized("Delete Deck"), role: .destructive) { deleteDeck = deck }
            } label: { Label(localized("Manage Deck"), systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
        }
    }

    private var folderRows: some View {
        ForEach(entry.folders) { folder in
            HStack {
                Button { navigation.present(.deckEditor(folder.deckID)) } label: {
                    Label(folderPath(folder), systemImage: "folder")
                }
                .buttonStyle(.borderless)
                Spacer()
                Menu {
                    Button(localized("Edit Folder")) {
                        folderEditor = FolderEdit(folder: folder, parent: folder.parentID)
                    }
                    Button(localized("Create Subfolder")) { folderEditor = FolderEdit(folder: nil, parent: folder.id) }
                    Button(localized("Duplicate Folder")) { Task { await model.duplicateFolder(folder) } }
                    Button(localized("Delete Folder"), role: .destructive) { pendingFolder = folder }
                } label: { Label(localized("Manage Folder"), systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
            }
        }
    }

    private func folderPath(_ folder: Folder) -> String {
        var path = [folder.name]
        var parent = folder.parentID
        while let id = parent, let node = entry.folders.first(where: { $0.id == id }), path.count < 8 {
            path.append(node.name)
            parent = node.parentID
        }
        return path.reversed().joined(separator: " / ")
    }

    private func exportSelected() async {
        do {
            exportFile = try await export(entry.id)
            exporting = true
        } catch {
            failedExport = true
        }
    }
}
