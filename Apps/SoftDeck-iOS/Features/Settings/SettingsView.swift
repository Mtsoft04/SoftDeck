import SoftDeckCloud
import SoftDeckDesignSystem
import SoftDeckModels
import SwiftUI

struct SettingsView: View {
    let model: LibraryModel
    let navigation: AppNavigation
    @State private var showSwitching = false
    @State private var showStudio = false
    @State private var showCloud = false

    var body: some View {
        Form {
            general
            appearance
            deck
            interaction
            devices
            Section {
                NavigationLink {
                    MobileSecurityCenter(model: model)
                } label: {
                    Label(localized("Security Center"), systemImage: "lock.shield")
                }
                .accessibilityIdentifier("settings-security")
            }
            about
            if let problem = model.problem {
                SDBanner(localized("Could not save"), message: problem, tone: .error)
            }
        }
        .sdScreen()
        .navigationTitle(localized("Settings"))
        .sheet(isPresented: $showSwitching) { ProfileSwitchingView(model: model) }
        .sheet(isPresented: $showCloud) {
            CloudPanel(library: model.store, vault: CloudKeyVault(store: model.dependencies.credentials),
                       allowsDailyBackups: !model.dependencies.isolatedUITest) { try? await model.reload() }
        }
        .sheet(isPresented: $showStudio) { StudioDownloadView(model: model) }
    }

    private var general: some View {
        Section(localized("General")) {
            Button(localized("Replay Onboarding")) { navigation.present(.onboarding) }
                .accessibilityIdentifier("settings-onboarding")
            Button(localized("Profile Switching")) { showSwitching = true }
            Button(localized("Macros")) { navigation.present(.macros) }.accessibilityIdentifier("settings-macros")
            Button(localized("Integrations & AI")) { navigation.present(.integrations) }
                .accessibilityIdentifier("settings-integrations")
            Button(localized("Plugins")) { navigation.present(.plugins) }
                .accessibilityIdentifier("settings-plugins")
            Button(localized("Cloud & Backup")) { showCloud = true }
                .accessibilityIdentifier("settings-cloud")
            LabeledContent(localized("Language"), value: localized("System per-app language"))
            Text(localized("Change SoftDeck’s language in the iOS Settings app.")).sdTypography(.footnote)
        }
    }

    private var appearance: some View {
        Section(localized("Appearance")) {
            Picker(localized("Appearance"), selection: preference(\.appearance)) {
                ForEach(ApplicationAppearance.allCases, id: \.self) { mode in Text(localized(mode.label)).tag(mode) }
            }
            .pickerStyle(.menu)
            .accessibilityValue(localized(model.settings.appearance.label))
            .accessibilityIdentifier("sd-appearance-picker")
            .disabled(model.busy)
        }
    }

    private var deck: some View {
        Section(localized("Deck Preferences")) {
            Stepper(localized("Preferred columns: %lld", model.settings.deck.columns), value: columns, in: 1 ... 8)
                .accessibilityIdentifier("settings-columns")
            Stepper(localized("Button spacing: %lld", model.settings.deck.spacing), value: spacing, in: 0 ... 32)
            Picker(localized("Corner Radius"), selection: radius) {
                ForEach(SDRadius.allCases, id: \.self) { radius in
                    Text(radius.rawValue.formatted()).tag(Int(radius.rawValue))
                }
            }
            SDToggle(localized("Show Button Titles"), isOn: titles)
                .accessibilityIdentifier("settings-titles")
            SDToggle(localized("Keep Screen Awake in Fullscreen"), isOn: keepAwake)
                .accessibilityIdentifier("settings-awake")
        }
        .disabled(model.busy)
    }

    private var interaction: some View {
        Section(localized("Interaction")) {
            SDToggle(localized("Haptic Feedback"), isOn: preference(\.hapticsEnabled))
                .accessibilityIdentifier("settings-haptics")
            SDToggle(localized("Animations"), isOn: animations)
            Text(localized("System Reduce Motion takes precedence.")).sdTypography(.footnote)
        }
        .disabled(model.busy)
    }

    private var devices: some View {
        Section(localized("Devices")) {
            Button(localized("Desktop Agent Information")) { navigation.present(.agentSetup) }
            if model.control.enabled {
                Button(localized("Download Studio Deck")) { showStudio = true }
                MobileControlPreferences(control: model.control)
            }
        }
    }

    private var about: some View {
        let config = model.dependencies.configuration
        return Section(localized("About")) {
            LabeledContent(localized("Application"), value: config.displayName)
            LabeledContent(localized("Version"), value: config.version.version)
            LabeledContent(localized("Build"), value: config.version.build)
            LabeledContent(localized("Environment"), value: localized(config.environment.displayName))
            #if DEBUG
                Button("Design System Gallery") { navigation.present(.gallery) }
                    .accessibilityIdentifier("sd-open-gallery")
            #endif
        }
    }

    private func preference<Value>(_ path: WritableKeyPath<ApplicationSettings, Value>) -> Binding<Value> {
        Binding(get: { model.settings[keyPath: path] }, set: { value in
            Task {
                let saved = await model.changeSettings { $0[keyPath: path] = value }
                if saved {
                    SDHaptics(output: SDPlatformHaptics()).play(.selection, enabled: model.settings.hapticsEnabled)
                }
            }
        })
    }

    private var columns: Binding<Int> {
        deckPreference(\.columns) { .columns($0) }
    }

    private var spacing: Binding<Int> {
        deckPreference(\.spacing) { .spacing($0) }
    }

    private var radius: Binding<Int> {
        deckPreference(\.radius) { .radius($0) }
    }

    private var titles: Binding<Bool> {
        deckPreference(\.showTitles) { .titles($0) }
    }

    private var keepAwake: Binding<Bool> {
        deckPreference(\.keepAwake) { .awake($0) }
    }

    private var animations: Binding<Bool> {
        deckPreference(\.animations) { .animations($0) }
    }

    private func deckPreference<Value>(
        _ path: KeyPath<DeckPreferences, Value>, change: @escaping (Value) -> DeckPreferenceChange
    ) -> Binding<Value> {
        Binding(get: { model.settings.deck[keyPath: path] }, set: { value in
            let update = change(value)
            Task { _ = await model.changeSettings { $0.deck = try update.apply(to: $0.deck) } }
        })
    }
}

private struct MobileSecurityCenter: View {
    let model: LibraryModel
    @State private var trustedCount: Int?

    var body: some View {
        Form {
            LabeledContent(localized("Trusted devices"), value: trustedCount?.formatted() ?? localized("Unavailable"))
                .accessibilityIdentifier("security-trusted-count")
            LabeledContent(localized("Control Connection"),
                           value: localized(model.control.enabled ? model.control.phase.rawValue : "Unavailable"))
                .accessibilityIdentifier("security-control-status")
        }
        .sdScreen()
        .navigationTitle(localized("Security Center"))
        .task {
            trustedCount = try? await model.dependencies.pairingTrust.list().filter { $0.status == .trusted }.count
        }
    }
}

enum DeckPreferenceChange {
    case columns(Int), spacing(Int), radius(Int), titles(Bool), awake(Bool), animations(Bool)

    func apply(to old: DeckPreferences) throws -> DeckPreferences {
        var (columns, spacing, radius) = (old.columns, old.spacing, old.radius)
        var (titles, awake, animations) = (old.showTitles, old.keepAwake, old.animations)
        switch self {
        case let .columns(value): columns = value
        case let .spacing(value): spacing = value
        case let .radius(value): radius = value
        case let .titles(value): titles = value
        case let .awake(value): awake = value
        case let .animations(value): animations = value
        }
        return try DeckPreferences(columns: columns, spacing: spacing, radius: radius, showTitles: titles,
                                   keepAwake: awake, animations: animations)
    }
}
