import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckStorage
import SwiftUI

struct AppRootView: View {
    @Environment(\.sdTheme) private var resolvedTheme
    let bootstrap: AppBootstrapper
    let theme: SDThemeManager
    let idleTimer: IdleTimer
    let initialAppearance: SDThemeMode

    var body: some View {
        Group {
            switch bootstrap.state {
            case .idle, .loading:
                VStack(spacing: SDSpacing.standard.rawValue) {
                    Image("SoftDeckMark").resizable().scaledToFit()
                        .frame(width: SDSize.imageThumbnail, height: SDSize.imageThumbnail)
                        .accessibilityHidden(true)
                    Text("SoftDeck").sdTypography(.largeTitle).accessibilityAddTraits(.isHeader)
                    SDSpinner(localized("Loading your library"))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .sdScreen()
                .accessibilityIdentifier("bootstrap-loading")
            case .failed:
                let message = localized("Your data was kept. Try opening it again.")
                let retry: () -> Void = { Task { await bootstrap.start(appearance: initialAppearance) } }
                SDErrorState(localized("Could not open your library"), message: message,
                             retryLabel: localized("Try Again"), retry: retry)
                    .sdScreen()
                    .accessibilityIdentifier("bootstrap-error")
            case let .ready(model):
                ready(model)
            }
        }
        .task { await bootstrap.start(appearance: initialAppearance) }
    }

    private func ready(_ model: LibraryModel) -> some View {
        Group {
            if model.settings.onboardingCompleted {
                ApplicationShell(model: model, idleTimer: idleTimer)
            } else {
                VStack {
                    if let problem = model.problem {
                        SDBanner(localized("Could not save"), message: problem, tone: .error)
                    }
                    OnboardingView(saving: model.busy) {
                        Task { _ = await model.changeSettings { $0.onboardingCompleted = true } }
                    }
                }
                .background(resolvedTheme[.background])
            }
        }
        .onChange(of: model.settings.appearance, initial: true) { _, appearance in theme.mode = appearance }
        .transaction { transaction in
            if !model.settings.deck.animations {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }
}

private struct ApplicationShell: View {
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.scenePhase) private var scenePhase
    @SceneStorage("softdeck.shell.selected-tab") private var savedTab = ShellTab.deck.rawValue
    @State private var navigation = AppNavigation()
    @State private var lifecycle = AppLifecycleModel()
    @State private var columns: NavigationSplitViewVisibility = .all
    let model: LibraryModel
    let idleTimer: IdleTimer

    var body: some View {
        @Bindable var navigation = navigation
        Group {
            if width == .regular {
                NavigationSplitView(columnVisibility: $columns) {
                    List(selection: sidebarSelection) {
                        ForEach(ShellTab.allCases) { tab in
                            Label(tab.title, systemImage: tab.icon)
                                .accessibilityIdentifier("shell-tab-\(tab.rawValue)")
                                .tag(tab)
                        }
                    }
                    .navigationTitle("SoftDeck")
                } detail: {
                    stack(navigation.tab)
                }
                .navigationSplitViewStyle(.balanced)
            } else {
                SDTabBar(selection: $navigation.tab) {
                    ForEach(ShellTab.allCases) { tab in
                        stack(tab)
                            .tabItem {
                                Label(tab.title, systemImage: tab.icon)
                                    .accessibilityIdentifier("shell-tab-\(tab.rawValue)")
                            }
                            .tag(tab)
                    }
                }
            }
        }
        .onAppear { navigation.tab = ShellTab(rawValue: savedTab) ?? .deck }
        .onChange(of: navigation.tab) { _, tab in
            savedTab = tab.rawValue
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            model.macros.setForeground(phase == .active)
            model.integrations.setActive(phase == .active)
            model.plugins.setActive(phase == .active)
            switch phase {
            case .active:
                lifecycle.update(.active)
                Task {
                    if scenePhase == .active {
                        await model.control.activate()
                    }
                }
            case .background:
                lifecycle.update(.background)
                model.control.background()
            default: lifecycle.update(.inactive)
            }
        }
        .onChange(of: model.control.connectionState) { _, _ in
            model.macros.sessionChanged(model.macroSession)
        }
        .task(id: switchInput) {
            if switchInput.session != nil {
                try? await Task.sleep(for: .milliseconds(500))
                if !Task.isCancelled {
                    await model.automaticSwitch(fullscreen: switchInput.fullscreen)
                }
            }
        }
        .task(id: scenePhase == .active && model.control.phase == .connected ? model.control.selected : nil) {
            if scenePhase == .active, model.control.phase == .connected, let agent = model.control.selected {
                await model.syncFollowedStudioDecks(from: agent)
            }
        }
        .task { await model.home.observeConnectionStatus(events: model.dependencies.events) }
        .sheet(item: sheet) { modal in sheetView(modal) }
        .fullScreenCover(item: fullscreen) { modal in
            switch modal {
            case let .deckEditor(deck): DeckEditorScreen(library: model, deckID: deck)
            case .fullscreen: FullscreenDeck(model: model, navigation: navigation, idleTimer: idleTimer)
            default: EmptyView()
            }
        }
    }

    private var switchInput: AutomaticSwitchInput {
        let session: AuthenticatedSession? = if case let .connected(value) = model.control.connectionState {
            value
        } else {
            nil
        }
        let context = session == nil ? nil : model.control.activeApplication
        var policy = model.workspace
        policy.recent = []
        for id in Array(policy.profiles.keys) {
            policy.profiles[id]?.lastDeck = nil
        }
        let fullscreen = if case .fullscreen = navigation.modal {
            true
        } else {
            false
        }
        return AutomaticSwitchInput(session: session?.id, context: context, workspace: policy,
                                    editor: model.editingDeck, fullscreen: fullscreen)
    }

    private var sidebarSelection: Binding<ShellTab?> {
        Binding(get: { navigation.tab }, set: {
            if let tab = $0 {
                navigation.tab = tab
            }
        })
    }

    private var sheet: Binding<ShellModal?> {
        Binding(get: { fullscreen.wrappedValue == nil ? navigation.modal : nil }, set: { value in
            if fullscreen.wrappedValue == nil {
                navigation.modal = value
            }
        })
    }

    private var fullscreen: Binding<ShellModal?> {
        Binding(get: { cover }, set: { value in
            if cover != nil {
                navigation.modal = value
            }
        })
    }

    private var cover: ShellModal? {
        switch navigation.modal {
        case .fullscreen, .deckEditor: navigation.modal
        default: nil
        }
    }

    private func stack(_ tab: ShellTab) -> some View {
        NavigationStack(path: navigation.binding(for: tab)) {
            tabBody(tab).navigationDestination(for: AppRoute.self) { route in
                routeView(route)
            }
        }
    }

    @ViewBuilder private func routeView(_ route: AppRoute) -> some View {
        switch route {
        case let .profileDetail(id): ProfilesView(model: model, navigation: navigation, detailID: id)
        case let .deviceDetail(id): DeviceDetail(id: id, model: model)
        case .dashboard, .deck: tabBody(.deck)
        case .profiles: tabBody(.profiles)
        case .devices: tabBody(.devices)
        case .settings: tabBody(.settings)
        }
    }

    @ViewBuilder private func tabBody(_ tab: ShellTab) -> some View {
        switch tab {
        case .deck: HomeView(model: model, navigation: navigation)
        case .profiles: ProfilesView(model: model, navigation: navigation)
        case .devices: DevicesView(model: model, navigation: navigation)
        case .settings: SettingsView(model: model, navigation: navigation)
        }
    }

    @ViewBuilder private func sheetView(_ modal: ShellModal) -> some View {
        switch modal {
        case let .profile(profile): ProfileEditor(model: model, original: profile)
        case .agentSetup: AgentInformationView()
        case .pairing: MobilePairingView(dependencies: model.dependencies)
        case .macros: MacroManager(library: model)
        case .integrations: IntegrationCenter(model: model)
        case .plugins: PluginManager(model: model)
        case .onboarding: OnboardingView(saving: false) { navigation.modal = nil }
        #if DEBUG
            case .gallery: SDDesignGallery { navigation.modal = nil }
        #endif
        case .fullscreen, .deckEditor: EmptyView()
        }
    }
}

private struct FullscreenDeck: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var owner = UUID()
    let model: LibraryModel
    let navigation: AppNavigation
    let idleTimer: IdleTimer

    var body: some View {
        HomeView(model: model, navigation: navigation, fullscreen: true) {
            navigation.modal = nil
        }
        .onChange(of: keepAwake, initial: true) { _, enable in idleTimer.keepAwake(enable, owner: owner) }
        .onDisappear { idleTimer.keepAwake(false, owner: owner) }
    }

    private var keepAwake: Bool {
        scenePhase == .active && model.settings.deck.keepAwake
    }
}

#Preview {
    let theme = SDThemeManager()
    SDThemeEnvironment(manager: theme) {
        AppRootView(bootstrap: AppBootstrapper { try await SwiftDataLibrary.open(inMemory: true) },
                    theme: theme, idleTimer: IdleTimer(), initialAppearance: .dark)
    }
}

private struct AutomaticSwitchInput: Equatable {
    let session: SessionID?
    let context: String?
    let workspace: WorkspacePreferences
    let editor: DeckID?
    let fullscreen: Bool
}
