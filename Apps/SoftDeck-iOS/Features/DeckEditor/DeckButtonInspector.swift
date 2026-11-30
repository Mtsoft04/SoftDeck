import PhotosUI
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SwiftUI

struct DeckButtonInspector: View {
    @State private var draft: TileDraft
    @State private var image: Data?
    @State private var photo: PhotosPickerItem?
    @State private var problem: String?
    @State private var importingPhoto = false
    @State private var actionSearch = ""
    @State private var showActions = false
    @State private var resources: [ResourceSummary] = []
    @State private var resourceSearch = ""
    @State private var resourceProblem = false
    let control: MobileControlModel
    let profiles: [ProfileSummary]
    let macros: [MacroDefinition]
    let integrations: [IntegrationDefinition]
    let pluginChoices: [PluginController.Choice]
    let owner: ProfileID
    let close: () -> Void
    let apply: (DeckButton, Data?) -> Bool

    private static let symbols = [
        "bolt", "play.fill", "pause.fill", "speaker.wave.2", "speaker.slash",
        "music.note", "mic", "camera", "video", "display", "keyboard", "star",
        "heart", "lightbulb", "folder", "globe", "moon", "sun.max", "gear",
    ]

    init(
        draft: TileDraft, image: Data?, profiles: [ProfileSummary], owner: ProfileID, macros: [MacroDefinition],
        integrations: [IntegrationDefinition], pluginChoices: [PluginController.Choice], control: MobileControlModel,
        close: @escaping () -> Void, apply: @escaping (DeckButton, Data?) -> Bool
    ) {
        self.profiles = profiles
        self.macros = macros
        self.integrations = integrations
        self.pluginChoices = pluginChoices
        self.control = control
        self.owner = owner
        _draft = State(initialValue: draft)
        _image = State(initialValue: image)
        self.close = close
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(localized("Button Properties")) {
                    TextField(localized("Button Title"), text: $draft.title)
                        .accessibilityIdentifier("tile-title")
                    Toggle(localized("Enabled"), isOn: $draft.enabled)
                }
                Section(localized("Appearance")) {
                    appearance
                }
                Section(localized("Action Library")) {
                    Button { showActions = true } label: {
                        LabeledContent(localized("Mac audio action"),
                                       value: draft.audio.map { localized("deck.audio.\($0.rawValue)") }
                                           ?? localized("No action"))
                    }
                    .accessibilityIdentifier("tile-audio-action")
                    Text(localized("Audio commands require permission on the Mac for the current session."))
                        .font(.footnote)
                }
                resourcePicker
                Section(localized("Local Navigation")) { navigationPicker }
                if !macros.isEmpty || draft.macro != nil {
                    Section(localized("Macros")) { macroPicker }
                }
                if !integrations.isEmpty || draft.integration != nil {
                    Section(localized("Integrations & AI")) { integrationPicker }
                }
                if !pluginChoices.isEmpty || draft.plugin != nil {
                    Section(localized("Plugins")) { pluginPicker }
                }
                if let problem {
                    Text(problem).foregroundStyle(.red)
                }
                if importingPhoto {
                    ProgressView(localized("Preparing image"))
                }
            }
            .navigationTitle(localized("Edit Tile"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { close() }.accessibilityIdentifier("tile-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Apply")) { save() }
                        .disabled(importingPhoto)
                        .accessibilityIdentifier("tile-save")
                }
            }
            .sheet(isPresented: $showActions) { actions }
            .onChange(of: draft.plugin) { _, value in
                if value != nil {
                    draft.audio = nil
                    draft.resources = []
                    draft.navigationAction = nil
                    draft.macro = nil
                    draft.integration = nil
                }
            }
            .onChange(of: draft.integration) { _, value in
                if value != nil {
                    draft.audio = nil
                    draft.resources = []
                    draft.navigationAction = nil
                    draft.macro = nil
                    draft.plugin = nil
                }
            }
            .onChange(of: draft.macro) { _, value in
                if value != nil {
                    draft.audio = nil
                    draft.resources = []
                    draft.navigationAction = nil
                    draft.integration = nil
                    draft.plugin = nil
                }
            }
            .onChange(of: draft.navigationAction) { _, value in
                if value != nil {
                    draft.audio = nil
                    draft.resources = []
                    draft.macro = nil
                    draft.integration = nil
                    draft.plugin = nil
                }
            }
        }
        .task(id: photo) {
            guard let photo else { return }
            importingPhoto = true
            defer {
                if self.photo == photo {
                    importingPhoto = false
                }
            }
            do {
                guard let result = try await photo.loadTransferable(type: EditorPhoto.self) else {
                    problem = localized("This photo could not be imported.")
                    return
                }
                try Task.checkCancellation()
                guard self.photo == photo else { return }
                draft.icon = IconReference(rawValue: "asset." + UUID().uuidString)
                image = result.jpeg
                problem = nil
            } catch is CancellationError {
                return
            } catch {
                problem = localized("This photo could not be imported.")
            }
        }
    }

    @ViewBuilder
    private var appearance: some View {
        Picker(localized("Tile Color"), selection: $draft.tint) {
            Text(localized("Automatic")).tag(nil as UInt32?)
            ForEach(SDBrandColor.allCases, id: \.self) { color in
                Text(localized(String(describing: color).capitalized)).tag(Optional(color.rawValue))
            }
            if let tint = draft.tint, !SDBrandColor.allCases.contains(where: { $0.rawValue == tint }) {
                Text(localized("Custom")).tag(Optional(tint))
            }
        }
        Picker(localized("Icon"), selection: $draft.icon) {
            Text(localized("Automatic")).tag(nil as IconReference?)
            ForEach(Self.symbols, id: \.self) { symbol in
                Label(symbol, systemImage: symbol).tag(IconReference(rawValue: symbol))
            }
            if let icon = draft.icon, !Self.symbols.contains(icon.rawValue) {
                Text(localized("Custom")).tag(Optional(icon))
            }
        }
        PhotosPicker(selection: $photo, matching: .images) {
            Label(localized("Choose Photo"), systemImage: "photo")
        }
        if let image, draft.icon?.rawValue.hasPrefix("asset.") == true, let thumbnail = UIImage(data: image) {
            Image(uiImage: thumbnail).resizable().scaledToFit().frame(maxHeight: 100)
                .accessibilityLabel(localized("Button Preview"))
        }
    }

    private var customTint: Binding<Color> {
        Binding(get: {
            guard let tint = draft.tint else { return .accentColor }
            return Color(red: Double((tint >> 16) & 0xFF) / 255,
                         green: Double((tint >> 8) & 0xFF) / 255, blue: Double(tint & 0xFF) / 255)
        }, set: { color in
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil) else { return }
            let channels = [red, green, blue].map { UInt32((max(0, min(1, $0)) * 255).rounded()) }
            draft.tint = channels[0] << 16 | channels[1] << 8 | channels[2]
        })
    }
}

private extension DeckButtonInspector {
    private var pluginPicker: some View {
        Picker(localized("Plugin Action"), selection: $draft.plugin) {
            Text(localized("No action")).tag(PluginActionReference?.none)
            if let missing = draft.plugin, !pluginChoices.contains(where: { $0.reference == missing }) {
                Text(localized("Plugin action unavailable")).tag(Optional(missing))
            }
            ForEach(pluginChoices) { choice in
                Text(verbatim: choice.title).tag(Optional(choice.reference))
            }
        }
        .accessibilityIdentifier("tile-plugin-action")
    }

    private var integrationPicker: some View {
        Picker(localized("Review and Run"), selection: $draft.integration) {
            Text(localized("No action")).tag(IntegrationID?.none)
            if let id = draft.integration, !integrations.contains(where: { $0.id == id }) {
                Text(localized("Unconfigured")).tag(Optional(id))
            }
            ForEach(integrations) { integration in
                Text(verbatim: integration.name).tag(Optional(integration.id))
            }
        }
        .accessibilityIdentifier("tile-integration")
    }

    private var macroPicker: some View {
        Picker(localized("Run Macro"), selection: $draft.macro) {
            Text(localized("No action")).tag(nil as MacroID?)
            if let id = draft.macro, !macros.contains(where: { $0.id == id }) {
                Text(localized("Deleted Macro")).tag(Optional(id))
            }
            ForEach(macros) { macro in
                Text(macro.name).tag(Optional(macro.id)).disabled(!macro.metadata.enabled)
            }
        }
        .accessibilityIdentifier("tile-macro")
    }

    private var navigationPicker: some View {
        let entry = profiles.first { $0.id == owner }
        return Picker(localized("Navigate To"), selection: $draft.navigationAction) {
            Text(localized("No action")).tag(nil as LocalNavigation?)
            Text(localized("Home")).tag(Optional(LocalNavigation.home))
            Text(localized("Back")).tag(Optional(LocalNavigation.back))
            ForEach(entry?.folders ?? []) { folder in
                Label(folder.name, systemImage: "folder").tag(Optional(LocalNavigation.folder(folder.id)))
            }
            ForEach(entry?.decks ?? []) { deck in
                Label(deck.name, systemImage: "square.grid.2x2").tag(Optional(LocalNavigation.deck(deck.id)))
            }
            ForEach(profiles) { profile in
                Label(profile.profile.name, systemImage: "square.stack")
                    .tag(Optional(LocalNavigation.profile(profile.id)))
            }
        }
    }

    private var resourcePicker: some View {
        Section(localized("Desktop Resources")) {
            Button(localized("Get Approved Resources")) {
                Task {
                    do {
                        resources = try await control.requestResources()
                        resourceProblem = false
                    } catch {
                        resources = []
                        resourceProblem = true
                    }
                }
            }
            if resourceProblem {
                Text(localized("Connect and allow approved resources in the Mac Agent.")).font(.footnote)
            }
            if !resources.isEmpty {
                TextField(localized("Search Resources"), text: $resourceSearch)
                ForEach(resources.filter {
                    resourceSearch.isEmpty || $0.name.localizedStandardContains(resourceSearch)
                }) { resource in
                    Menu {
                        ForEach(resource.modes, id: \.self) { mode in
                            Button(localized(mode.rawValue.capitalized)) {
                                draft.audio = nil
                                draft.navigationAction = nil
                                draft.macro = nil
                                draft.integration = nil
                                draft.plugin = nil
                                draft.resources.removeAll { $0.agentID == resource.agentID }
                                draft.resources.append(ResourceBinding(agentID: resource.agentID,
                                                                       resourceID: resource.id, mode: mode))
                                if draft.title.isEmpty { draft.title = resource.name }
                            }
                        }
                    } label: {
                        LabeledContent(resource.name, value: localized(resource.availability.rawValue))
                    }
                }
            }
            if !draft.resources.isEmpty {
                Text(localized("Bound desktops: %lld", draft.resources.count))
                Button(localized("Clear Resource Bindings"), role: .destructive) { draft.resources = [] }
            }
        }
    }

    private var actions: some View {
        NavigationStack {
            List {
                Button(localized("No action")) { draft.audio = nil; showActions = false }
                ForEach(ControlAudioAction.allCases, id: \.self) { action in
                    let name = localized("deck.audio.\(action.rawValue)")
                    if actionSearch.isEmpty || name.localizedCaseInsensitiveContains(actionSearch) {
                        Button {
                            draft.navigationAction = nil
                            draft.macro = nil
                            draft.integration = nil
                            draft.plugin = nil
                            draft.resources = []
                            draft.audio = action
                            showActions = false
                        } label: {
                            Label(name, systemImage: "speaker.wave.2")
                        }
                    }
                }
            }
            .searchable(text: $actionSearch)
            .navigationTitle(localized("Action Library"))
            .toolbar { Button(localized("Done")) { showActions = false } }
        }
    }

    private func save() {
        do {
            let input = try draft.input()
            let button = try DeckButton(id: draft.original?.id ?? ButtonID(), deckID: draft.deckID, title: input.title,
                                        position: input.position, appearance: input.appearance,
                                        isEnabled: input.isEnabled, bindings: input.bindings)
            let asset = draft.icon?.rawValue.hasPrefix("asset.") == true ? image : nil
            if apply(button, asset) {
                close()
            } else {
                problem = localized("Could not update this button.")
            }
        } catch {
            problem = localized("Enter a valid button title.")
        }
    }
}
