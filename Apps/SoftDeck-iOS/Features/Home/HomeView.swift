import SoftDeckDesignSystem
import SoftDeckModels
import SwiftUI

struct HomeView: View {
    @Environment(\.sdTheme) private var theme
    @State private var showQuickProfiles = false
    @State private var showIntegration = false
    @State private var thumbnails: [String: UIImage] = [:]
    let model: LibraryModel
    let navigation: AppNavigation
    var fullscreen = false
    var exit: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .vertical) {
            region(brief: false).frame(minHeight: SDSize.deckComfortable + SDSpacing.extraLarge.rawValue)
            region(brief: true)
        }
        .padding(SDSpacing.standard.rawValue)
        .environment(\.sdImages, SDImageProvider { reference in thumbnails[reference].map(Image.init(uiImage:)) })
        .onChange(of: model.selection?.images, initial: true) { _, images in
            thumbnails = images?.compactMapValues { UIImage(data: $0) } ?? [:]
        }
        .sheet(isPresented: $showQuickProfiles) { QuickProfileSwitcher(model: model, navigation: navigation) }
        .sheet(isPresented: Binding(
            get: { model.integrations.review?.startsMacro == true && navigation.modal?.id != "macros" },
            set: {
                if !$0, model.integrations.review?.startsMacro == true {
                    model.integrations.review = nil
                }
            }
        )) { IntegrationRunSheet(controller: model.integrations, startsMacro: true) }
        .sheet(isPresented: $showIntegration, onDismiss: model.plugins.completedReview) {
            IntegrationRunSheet(controller: model.integrations)
        }
        .sdScreen()
        .modifier(SDNavigationBar(fullscreen ? "" : model.selection?.deck.name ?? localized("Deck")))
    }

    private func region(brief: Bool) -> some View {
        VStack(alignment: .leading, spacing: SDSpacing.compact.rawValue) {
            toolbar
            if !brief, !fullscreen {
                profileSelector
                folderNavigation
                let agent = model.home.connectionStatus == .connected ? model.control.name : nil
                Text(agent ?? localized("No active device"))
                    .sdTypography(.footnote).foregroundStyle(theme[.textSecondary])
            }
            if model.macros.busy, let name = model.macros.name {
                Button {
                    navigation.present(.macros)
                } label: {
                    Label(name, systemImage: "bolt.square").font(.footnote)
                }
                .accessibilityHint(localized("Execution Monitor"))
            }
            if let message = model.plugins.message {
                Text(verbatim: message).font(.footnote).accessibilityIdentifier("plugin-deck-result")
            }
            if let notice = model.notice {
                feedback(notice, brief: brief)
            }
            if let problem = model.problem {
                SDBanner(localized("Could not save"), message: problem, tone: .error)
            }
            grid
        }
    }

    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                connection
                Spacer()
                controls
            }
            VStack(alignment: .leading) { connection; controls }
        }
    }

    private var connection: some View {
        let label = localized(SDConnectionPresentation(state: model.home.sessionState).label)
        return SDConnectionIndicator(state: model.home.sessionState, label: label)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(localized("Connection"))
            .accessibilityValue(label)
            .accessibilityIdentifier("connection-status")
    }

    private var controls: some View {
        HStack {
            if let exit {
                SDButton(localized("Exit Fullscreen"), variant: .outline, size: .small, action: exit)
                    .accessibilityIdentifier("deck-exit-fullscreen")
            } else {
                SDButton(localized("Edit Deck"), variant: .outline, size: .small) {
                    if let id = model.selection?.deck.id {
                        navigation.present(.deckEditor(id))
                    }
                }
                .accessibilityIdentifier("deck-edit")
                .disabled(model.selection == nil || model.busy)
                let metadata = SDAccessibility(label: localized("Fullscreen"), identifier: "deck-fullscreen")
                SDIconButton(.symbol("arrow.up.left.and.arrow.down.right"), accessibility: metadata) {
                    navigation.present(.fullscreen)
                }
                .disabled(model.selection == nil || model.busy)
            }
        }
    }

    private var profileSelector: some View {
        let enabled = model.profiles.filter { model.workspace.profiles[$0.id]?.disabled != true }
        let ordered = enabled.filter { model.workspace.profiles[$0.id]?.favorite == true }
            + enabled.filter { model.workspace.profiles[$0.id]?.favorite != true }
        let profiles = ordered.map { SDProfilePresentation(profile: $0.profile) }
        let selection = Binding(get: { model.settings.activeProfileID }, set: { id in
            Task { await model.select(profile: id) }
        })
        let decks = model.profiles.first(where: { $0.id == selection.wrappedValue })?.decks ?? []
        return ViewThatFits(in: .horizontal) {
            HStack {
                selector(profiles, selection: selection)
                quickProfiles
                if decks.count > 1 {
                    deckPicker(decks)
                }
            }
            VStack(alignment: .leading) {
                selector(profiles, selection: selection)
                quickProfiles
                if decks.count > 1 {
                    deckPicker(decks)
                }
            }
        }
        .disabled(model.busy)
    }

    private var quickProfiles: some View {
        Button { showQuickProfiles = true } label: {
            Label(localized("Quick Profile Switcher"), systemImage: "square.stack")
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("quick-profile-switcher")
    }

    private func selector(_ options: [SDProfilePresentation], selection: Binding<ProfileID?>) -> some View {
        let empty = localized("No profile")
        let title = localized("Profile")
        return SDProfileSelector(profiles: options, selection: selection, title: title, emptyTitle: empty)
            .pickerStyle(.menu)
            .accessibilityIdentifier("deck-profile-picker")
    }

    private func deckPicker(_ decks: [SoftDeckModels.Deck]) -> some View {
        let selection = Binding(get: { model.settings.activeDeckID }, set: { id in
            guard let id else { return }
            Task { await model.select(deck: id) }
        })
        return Picker(localized("Deck"), selection: selection) {
            ForEach(decks) { deck in Text(deck.name).tag(Optional(deck.id)) }
        }
        .pickerStyle(.menu)
    }
}

private extension HomeView {
    @ViewBuilder private var grid: some View {
        if let display = model.selection {
            if let grid = try? makeGrid(display) {
                grid.accessibilityIdentifier("deck-grid")
            } else {
                let message = localized("The grid configuration is invalid.")
                SDErrorState(localized("Unable to show this deck"), message: message)
            }
        } else if model.busy {
            SDSpinner(localized("Loading library"))
        } else if model.settings.activeProfileID == nil {
            SDEmptyState(localized("No profiles"), message: localized("Create a profile to start building a deck."))
            SDButton(localized("Go to Profiles")) { navigation.go(to: .profiles) }
        } else {
            SDEmptyState(localized("No decks"), message: localized("Create a deck for this profile."))
            SDButton(localized("Create Deck")) {
                Task {
                    await model.createDeck()
                    if let id = model.selection?.deck.id {
                        navigation.present(.deckEditor(id))
                    }
                }
            }
        }
    }

    private func makeGrid(_ display: DeckDisplay) throws -> some View {
        let configuration = try display.grid(preferences: model.settings.deck)
        let board = display.board
        return try SDDeckGrid(configuration: configuration, board: board) { slot, radius, _ in
            tile(display, slot: slot, radius: radius)
        }
    }

    private func tile(_ display: DeckDisplay, slot: SDDeckSlot, radius: SDRadius) -> some View {
        let button = slot.buttonID.flatMap { display.buttons[$0] }
        let title = button?.title ?? localized("Empty slot")
        let status = tileStatus(button)
        let appearance = button?.appearance.tint.map { SDDeckAppearance.colored(SDRGB($0)) } ?? .minimal
        var tile = SDDeckPresentation(id: slot.id, title: title, state: status, appearance: appearance, radius: radius)
        tile.showsTitle = model.settings.deck.showTitles || button == nil
        tile.stateText = status.label.isEmpty ? "" : localized(status.label)
        let symbol = button?.appearance.icon?.rawValue ?? (button == nil ? "square.dashed" : "bolt")
        tile.icon = editorIcon(symbol)
        if let button, !button.bindings.isEmpty, button.bindings.allSatisfy({ !$0.isEnabled }) {
            tile.subtitle = localized("Unconfigured")
        }
        tile.accessibility = SDAccessibility(label: title, hint: localized("Checks whether this action is available"),
                                             identifier: "deck-tile-\(slot.position.row)-\(slot.position.column)")
        return SDDeckButton(tile, interactions: SDDeckInteractions(tap: { intent in
            if intent == .activate, let button {
                Task {
                    await model.tapTile(button)
                    let integration = button.bindings.contains { IntegrationID(binding: $0) != nil }
                    showIntegration = model.plugins.pendingIntegration
                        || (integration && model.editingDeck == nil && button.isEnabled)
                }
            }
        }, longPress: { _ in
            if let button {
                model.inspectTile(button.id)
            }
        }, optionsLabel: localized("Open options")))
    }

    private func tileStatus(_ button: DeckButton?) -> SDDeckState {
        guard let button else { return .emptySlot }
        if !button.isEnabled {
            return .disabled
        }
        return model.selectedTile == button.id ? model.tileState : .normal
    }

    @ViewBuilder
    private func feedback(_ notice: DeckNotice, brief: Bool) -> some View {
        if notice == .saved || notice == .executed {
            let title = notice == .saved ? "Tile saved" : "Mac accepted the audio command"
            SDToast(localized(title), tone: .success, dismissLabel: localized("Dismiss notification"),
                    dismiss: model.clearNotice)
        } else {
            let key = switch notice {
            case .disconnected: "Disconnected. Desktop actions are unavailable."
            case .actionError(.unauthorized): "Allow audio commands for this session on your Mac"
            case let .actionError(failure): "control.error.\(failure.rawValue)"
            default: "Action unavailable"
            }
            let message = localized(key)
            if brief {
                Text(message).sdTypography(.footnote).accessibilityIdentifier("deck-offline-notice")
            } else {
                VStack(alignment: .leading) {
                    SDBanner(message, tone: .warning, announces: true)
                        .accessibilityIdentifier("deck-offline-notice")
                    HStack {
                        if !fullscreen {
                            let openDevices = { navigation.go(to: .devices) }
                            SDButton(localized("Open Devices"), variant: .ghost, size: .small, action: openDevices)
                        }
                        SDButton(localized("Dismiss"), variant: .ghost, size: .small, action: model.clearNotice)
                    }
                }
            }
        }
    }
}

private extension HomeView {
    @ViewBuilder private var folderNavigation: some View {
        let parent = model.breadcrumbs.last?.id
        let children = model.currentProfile?.folders.filter { $0.parentID == parent } ?? []
        if !model.breadcrumbs.isEmpty || !children.isEmpty {
            ScrollView(.horizontal) {
                HStack {
                    Button(localized("Home")) { Task { await model.navigate(.home) } }
                    ForEach(model.breadcrumbs) { folder in
                        Image(systemName: "chevron.forward").accessibilityHidden(true)
                        Button(folder.name) { Task { await model.navigate(.folder(folder.id)) } }
                    }
                    if !model.breadcrumbs.isEmpty {
                        Button(localized("Back")) { Task { await model.navigate(.back) } }
                    }
                    if !children.isEmpty {
                        Menu(localized("Folders")) {
                            ForEach(children) { folder in
                                Button(folder.name) { Task { await model.navigate(.folder(folder.id)) } }
                            }
                        }
                    }
                }
                .buttonStyle(.bordered)
            }
            .disabled(model.busy)
            .accessibilityIdentifier("folder-breadcrumbs")
        }
    }
}

private struct QuickProfileSwitcher: View {
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    let model: LibraryModel
    let navigation: AppNavigation

    var body: some View {
        NavigationStack {
            List {
                let enabled = model.profiles.filter { entry in
                    let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
                    let matches = entry.profile.name.range(of: search, options: options)
                    return model.workspace.profiles[entry.id]?.disabled != true && (search.isEmpty || matches != nil)
                }
                let favorites = enabled.filter { model.workspace.profiles[$0.id]?.favorite == true }
                let recent = model.workspace.recent.compactMap { id in enabled.first { $0.id == id } }
                if !favorites.isEmpty {
                    Section(localized("Favorites")) { rows(favorites) }
                }
                if !recent.isEmpty {
                    Section(localized("Recent Profiles")) { rows(recent) }
                }
                Section(localized("All Profiles")) { rows(enabled) }
                Button(localized("Manage Profiles")) {
                    dismiss()
                    navigation.go(to: .profiles)
                }
            }
            .searchable(text: $search)
            .navigationTitle(localized("Quick Profile Switcher"))
            .toolbar { Button(localized("Done")) { dismiss() } }
        }
    }

    private func rows(_ profiles: [ProfileSummary]) -> some View {
        ForEach(profiles) { entry in
            Button {
                Task {
                    await model.select(profile: entry.id)
                    if model.settings.activeProfileID == entry.id {
                        dismiss()
                    }
                }
            } label: {
                HStack {
                    SDProfileBadge(SDProfilePresentation(profile: entry.profile))
                    Spacer()
                    if model.settings.activeProfileID == entry.id {
                        Image(systemName: "checkmark").accessibilityLabel(localized("Active"))
                    }
                }
            }
            .disabled(model.busy)
        }
    }
}
