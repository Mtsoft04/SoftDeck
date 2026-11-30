import SoftDeckDesignSystem
import SoftDeckModels
import SwiftUI

struct AgentSettingsView: View {
    let model: AgentState
    @State private var draft: AgentPreferences?
    #if DEBUG
        @State private var showGallery = false
    #endif

    var body: some View {
        Form {
            if draft != nil {
                preferences
                login
                if model.configuration.environment != .production {
                    Section(agentText("Control connections")) {
                        AgentControlPreferences(control: model.control)
                    }
                }
                Section(agentText("Agent lifecycle")) {
                    LabeledContent(agentText("Agent status"), value: agentText(model.status.rawValue))
                    HStack { AgentLifecycleButtons(model: model) }
                }
            } else if model.bootstrapper.phase == .failed {
                Button(agentText("Retry")) { Task { await model.bootstrap() } }
            } else {
                SDSpinner(agentText("Loading Agent"))
            }
            if let error = model.settingsError {
                SDBanner(agentText(error), tone: .error)
            }
            #if DEBUG
                Button(agentText("Design System Gallery")) { showGallery = true }
                    .accessibilityIdentifier("sd-open-gallery")
            #endif
        }
        .formStyle(.grouped)
        .sdScreen()
        .onChange(of: model.localState?.preferences, initial: true) { _, value in draft = value }
        #if DEBUG
            .sheet(isPresented: $showGallery) {
                SDDesignGallery { showGallery = false }
                    .frame(minWidth: SDSize.readableWidth, minHeight: SDSize.galleryMinimumHeight)
            }
        #endif
    }

    private var preferences: some View {
        Section(agentText("Preferences")) {
            TextField(agentText("Device display name"), text: field(\.displayName, default: ""))
                .accessibilityIdentifier("agent-display-name")
            Picker(agentText("Appearance"), selection: field(\.appearance, default: .dark)) {
                ForEach(SDThemeMode.allCases, id: \.self) { mode in Text(agentText(mode.label)).tag(mode) }
            }
            .accessibilityIdentifier("sd-appearance-picker")
            Toggle(agentText("Show Dock icon"), isOn: field(\.showsDockIcon, default: false))
            Picker(agentText("Logging level"), selection: field(\.logLevel, default: "info")) {
                ForEach(["debug", "info", "error"], id: \.self) { level in Text(agentText(level)).tag(level) }
            }
            Toggle(agentText("Keep local diagnostic entries"), isOn: field(\.recordsDiagnostics, default: false))
            Button(agentText("Save Preferences")) {
                if let draft {
                    _ = model.updateSettings(draft)
                }
            }
            .disabled(draft == model.localState?.preferences)
            .accessibilityIdentifier("agent-save-settings")
        }
    }

    private var login: some View {
        Section(agentText("Launch at login")) {
            LabeledContent(agentText("Registration"), value: agentText(model.loginStatus.rawValue))
            if model.loginStatus == .approvalRequired {
                Text(agentText("Approve SoftDeck in System Settings → General → Login Items."))
            }
            if model.loginStatus == .disabled {
                Button(agentText("Enable Launch at Login")) { Task { await model.changeLogin(true) } }
                    .disabled(model.loginBusy)
            }
            if model.loginStatus == .enabled || model.loginStatus == .approvalRequired {
                Button(agentText("Disable Launch at Login")) { Task { await model.changeLogin(false) } }
                    .disabled(model.loginBusy)
            }
            Button(agentText("Refresh registration"), action: model.refreshLogin)
        }
    }

    private func field<Value>(
        _ keyPath: WritableKeyPath<AgentPreferences, Value>, default fallback: Value
    ) -> Binding<Value> {
        Binding(get: { draft?[keyPath: keyPath] ?? fallback }, set: { draft?[keyPath: keyPath] = $0 })
    }
}
