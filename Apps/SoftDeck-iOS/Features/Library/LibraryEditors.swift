import Foundation
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SwiftUI

struct ProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var profileDescription: String
    @State private var icon: String
    @State private var accent: UInt32?
    let model: LibraryModel
    let original: Profile?

    init(model: LibraryModel, original: Profile?) {
        self.model = model
        self.original = original
        _name = State(initialValue: original?.name ?? "")
        _profileDescription = State(initialValue: original?.description ?? "")
        _icon = State(initialValue: original?.icon?.rawValue ?? "")
        _accent = State(initialValue: original.flatMap { model.workspace.profiles[$0.id]?.accent })
    }

    var body: some View {
        NavigationStack {
            Form {
                SDTextField(localized("Profile Name"), text: $name, placeholder: localized("Enter a profile name"))
                    .accessibilityIdentifier("profile-name")
                TextField(localized("Description"), text: $profileDescription, axis: .vertical)
                Picker(localized("Icon"), selection: $icon) {
                    let symbols = Set(["star", "folder", "bolt", "music.note", "briefcase", icon]).sorted()
                    Text(localized("Automatic")).tag("")
                    ForEach(symbols, id: \.self) { symbol in
                        if !symbol.isEmpty {
                            Label(symbol, systemImage: symbol).tag(symbol)
                        }
                    }
                }
                Picker(localized("Accent Color"), selection: $accent) {
                    Text(localized("Automatic")).tag(nil as UInt32?)
                    ForEach(SDBrandColor.allCases, id: \.self) { color in
                        Text(localized(String(describing: color).capitalized)).tag(Optional(color.rawValue))
                    }
                }
                if let message = model.problem {
                    SDBanner(localized("Could not save"), message: message, tone: .error)
                }
            }
            .sdScreen()
            .navigationTitle(localized(original == nil ? "New Profile" : "Rename Profile"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { dismiss() }.disabled(model.busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Save")) {
                        Task {
                            let saved = await model.saveProfile(
                                name: name, original: original, description: profileDescription,
                                appearance: ProfileAppearanceEdit(icon: IconReference(rawValue: icon), accent: accent)
                            )
                            if saved {
                                dismiss()
                            }
                        }
                    }
                    .accessibilityIdentifier("profile-save")
                    .disabled(model.busy)
                }
            }
        }
        .interactiveDismissDisabled(model.busy)
    }
}

struct FolderEdit: Identifiable {
    let id = UUID()
    let folder: Folder?
    let parent: FolderID?
}

struct FolderEditor: View {
    @Environment(\.dismiss) private var dismiss
    let model: LibraryModel
    let entry: ProfileSummary
    let edit: FolderEdit
    @State private var name: String
    @State private var parent: FolderID?

    init(model: LibraryModel, entry: ProfileSummary, edit: FolderEdit) {
        self.model = model
        self.entry = entry
        self.edit = edit
        _name = State(initialValue: edit.folder?.name ?? "")
        _parent = State(initialValue: edit.parent)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(localized("Folder Name"), text: $name).accessibilityIdentifier("folder-name")
                Picker(localized("Parent Folder"), selection: $parent) {
                    Text(localized("Root")).tag(nil as FolderID?)
                    ForEach(entry.folders.filter { $0.id != edit.folder?.id }) { folder in
                        Text(folder.name).tag(Optional(folder.id))
                    }
                }
                if let problem = model.problem {
                    Text(problem).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized(edit.folder == nil ? "Create Folder" : "Edit Folder"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Save")) {
                        Task {
                            let saved = if let folder = edit.folder {
                                await model.updateFolder(folder, parent: parent, name: name)
                            } else {
                                await model.createFolder(profile: entry.id, parent: parent, name: name)
                            }
                            if saved {
                                dismiss()
                            }
                        }
                    }
                    .disabled(model.busy)
                    .accessibilityIdentifier("folder-save")
                }
            }
        }
    }
}

struct ProfileSwitchingView: View {
    @Environment(\.dismiss) private var dismiss
    let model: LibraryModel
    @State private var bundle = ""
    @State private var profile: ProfileID?
    @State private var deviceOnly = false
    @State private var priority = 0
    @State private var apps: [ControlApplication] = []

    var body: some View {
        NavigationStack {
            Form {
                Section(localized("Profile Switching")) {
                    Toggle(localized("Automatic Switching"), isOn: preference(\.automaticSwitching))
                    Toggle(localized("Lock Current Profile"), isOn: preference(\.locked))
                    Toggle(localized("Protect Fullscreen"), isOn: preference(\.protectFullscreen))
                }
                Section(localized("Application Mappings")) {
                    if !apps.isEmpty {
                        Picker(localized("Installed Applications"), selection: $bundle) {
                            Text(localized("Choose an App")).tag("")
                            if !bundle.isEmpty, !apps.contains(where: { $0.bundleIdentifier == bundle }) {
                                Text(bundle).tag(bundle)
                            }
                            ForEach(apps, id: \.bundleIdentifier) { app in
                                Text(app.name).tag(app.bundleIdentifier)
                            }
                        }
                    }
                    TextField(localized("Application Bundle ID"), text: $bundle)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Picker(localized("Profile"), selection: $profile) {
                        Text(localized("Choose a Profile")).tag(nil as ProfileID?)
                        ForEach(model.profiles) { entry in Text(entry.profile.name).tag(Optional(entry.id)) }
                    }
                    Stepper(localized("Priority: %lld", priority), value: $priority, in: -100 ... 100)
                    Toggle(localized("Selected Agent Only"), isOn: $deviceOnly).disabled(model.control.selected == nil)
                    Button(localized("Add Mapping"), action: add)
                        .disabled(!ProfileSwitchRule.validBundleID(bundle) || profile == nil || model.busy)
                    ForEach(model.workspace.rules) { rule in
                        ruleRow(rule)
                    }
                }
                if let device = model.control.selected {
                    deviceAssignment(device)
                }
                if let message = model.problem {
                    Text(message).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized("Profile Switching"))
            .toolbar { Button(localized("Done")) { dismiss() } }
        }
        .task { apps = await (try? model.control.installedApplications()) ?? [] }
    }

    private func preference(_ key: WritableKeyPath<WorkspacePreferences, Bool> & Sendable) -> Binding<Bool> {
        Binding(get: { model.workspace[keyPath: key] }, set: { value in
            Task { await model.updateWorkspace { $0[keyPath: key] = value } }
        })
    }

    private func add() {
        guard let profile, !deviceOnly || model.control.selected != nil else { return }
        let rule = ProfileSwitchRule(bundleIdentifier: bundle, profileID: profile,
                                     deviceID: deviceOnly ? model.control.selected : nil, priority: priority)
        Task { await model.updateWorkspace { $0.rules.append(rule) } }
    }

    private func ruleRow(_ rule: ProfileSwitchRule) -> some View {
        let name = model.profiles.first { $0.id == rule.profileID }?.profile.name ?? ""
        return Toggle(isOn: Binding(get: { rule.enabled }, set: { enabled in
            Task {
                await model.updateWorkspace { workspace in
                    if let index = workspace.rules.firstIndex(where: { $0.id == rule.id }) {
                        workspace.rules[index].enabled = enabled
                    }
                }
            }
        })) {
            VStack(alignment: .leading) {
                Text(rule.bundleIdentifier)
                Text(name).font(.caption)
            }
        }
        .contextMenu {
            Button(localized("Delete Mapping"), role: .destructive) {
                Task { await model.updateWorkspace { $0.rules.removeAll { $0.id == rule.id } } }
            }
        }
    }

    private func deviceAssignment(_ device: DeviceID) -> some View {
        Section(localized("Selected Agent Default")) {
            Picker(localized("Profile"), selection: Binding(
                get: { model.workspace.assignments[device]?.profileID },
                set: { id in
                    Task {
                        await model.updateWorkspace { $0.assignments[device] = id.map {
                            DeviceProfileAssignment(profileID: $0)
                        } }
                    }
                }
            )) {
                Text(localized("No profile")).tag(nil as ProfileID?)
                ForEach(model.profiles) { entry in Text(entry.profile.name).tag(Optional(entry.id)) }
            }
        }
    }
}

struct WorkspaceSearch: View {
    let model: LibraryModel
    let navigation: AppNavigation
    let entries: [ProfileSummary]
    let query: String

    var body: some View {
        ForEach(entries) { entry in
            if matches(entry.profile.name) || matches(entry.profile.description) {
                NavigationLink(value: AppRoute.profileDetail(entry.id)) { Text(entry.profile.name) }
            }
            ForEach(entry.decks.filter { matches($0.name) }) { deck in
                Button { navigation.present(.deckEditor(deck.id)) } label: {
                    Label("\(entry.profile.name) / \(deck.name)", systemImage: "square.grid.2x2")
                }
            }
            ForEach(entry.folders.filter { matches($0.name) }) { folder in
                Button { navigation.present(.deckEditor(folder.deckID)) } label: {
                    Label("\(entry.profile.name) / \(folder.name)", systemImage: "folder")
                }
            }
            ForEach(entry.buttons.filter { matches($0.title) }.prefix(100)) { button in
                Button { navigation.present(.deckEditor(button.deckID)) } label: {
                    Label("\(entry.profile.name) / \(button.title)", systemImage: "rectangle.grid.1x2")
                }
            }
        }
    }

    private func matches(_ text: String) -> Bool {
        text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: .current) != nil
    }
}

struct ProfileListRow: View {
    let model: LibraryModel
    let entry: ProfileSummary

    var body: some View {
        VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
            HStack {
                if let accent = model.workspace.profiles[entry.id]?.accent {
                    let color = SDRGB(accent)
                    Circle().fill(color.color)
                        .frame(width: 10, height: 10).accessibilityHidden(true)
                }
                SDProfileBadge(SDProfilePresentation(profile: entry.profile))
                if model.workspace.profiles[entry.id]?.favorite == true {
                    Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityLabel(localized("Favorites"))
                }
            }
            Text(localized("Decks: %lld · Buttons: %lld", entry.decks.count, entry.buttonCount)).sdTypography(.footnote)
            if model.settings.activeProfileID == entry.id {
                SDBadge(localized("Active"), tone: .success)
            }
        }
        .frame(minHeight: SDSize.touchTarget)
    }
}
