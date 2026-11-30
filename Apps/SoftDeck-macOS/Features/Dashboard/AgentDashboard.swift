import SoftDeckDesignSystem
import SoftDeckModels
import SwiftUI

struct AgentDashboard: View {
    let model: AgentState
    @Bindable var router: AgentRouter

    var body: some View {
        NavigationSplitView {
            List(AgentDestination.allCases, selection: $router.destination) { destination in
                Label(agentText(destination.rawValue), systemImage: destination.symbol)
                    .tag(destination)
                    .accessibilityIdentifier("agent-route-\(destination.symbol)")
            }
            .navigationTitle("SoftDeck")
            .navigationSplitViewColumnWidth(min: 155, ideal: 190, max: 240)
        } detail: {
            let destination = router.destination ?? .overview
            Group {
                switch destination {
                case .overview: AgentOverview(model: model, router: router)
                case .devices: AgentDevicesView(model: model)
                case .applications: AgentApplicationsView(model: model)
                case .permissions: AgentPermissionsView(model: model)
                case .capabilities: AgentCapabilitiesView(model: model)
                case .diagnostics: AgentDiagnosticsView(model: model, router: router)
                case .logs: AgentLogsView(log: model.log)
                case .settings: AgentSettingsView(model: model)
                }
            }
            .navigationTitle(agentText(destination.rawValue))
            .sdScreen()
        }
    }
}

private struct AgentOverview: View {
    let model: AgentState
    let router: AgentRouter
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SDSpacing.spacious.rawValue) {
                Button(agentText("Open Studio")) { openWindow(id: AgentRouter.studio) }
                    .accessibilityIdentifier("agent-dashboard-studio")
                if model.bootstrapper.phase == .failed {
                    let retry: () -> Void = { Task { await model.bootstrap() } }
                    SDErrorState(agentText("Could not open Agent settings"),
                                 message: agentText("The original data was kept."), retryLabel: agentText("Retry"),
                                 retry: retry)
                } else if model.bootstrapper.phase != .ready {
                    SDSpinner(agentText("Loading Agent"))
                } else {
                    summary
                    HStack { AgentLifecycleButtons(model: model) }
                    HStack {
                        Button(agentText("Settings")) { openSettings() }
                        Button(agentText("Review Permissions")) { router.destination = .permissions }
                        Button(agentText("Open Diagnostics")) { router.destination = .diagnostics }
                    }
                }
            }
            .padding(SDSpacing.spacious.rawValue)
            .frame(maxWidth: SDSize.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("agent-overview")
    }

    private var summary: some View {
        let identity = model.identity?.device.name ?? agentText("Unavailable")
        return SDPanel {
            VStack(alignment: .leading, spacing: SDSpacing.standard.rawValue) {
                Label(identity, systemImage: "desktopcomputer")
                    .sdTypography(.titleOne)
                    .accessibilityAddTraits(.isHeader)
                LabeledContent(agentText("Agent lifecycle"), value: agentText(model.status.rawValue))
                    .accessibilityIdentifier("agent-lifecycle-status")
                LabeledContent("macOS", value: model.system.version)
                LabeledContent(agentText("Version"), value: model.configuration.version.version)
                LabeledContent(agentText("Build"), value: model.configuration.version.build)
                LabeledContent(agentText("Environment"), value: agentText(model.configuration.environment.displayName))
                LabeledContent(agentText("Connected devices"), value: model.connectedDeviceCount.formatted())
                let installed = model.registry.catalog.applications.count.formatted()
                LabeledContent(agentText("Installed applications"), value: installed)
                LabeledContent(agentText("Available capabilities"), value: model.availableCapabilities.formatted())
                let permissions = model.permissionStatus.values.filter { $0 == .granted }.count.formatted()
                LabeledContent(agentText("Verified permissions"), value: permissions)
                LabeledContent(agentText("Application registry"), value: agentText(model.registry.health.rawValue))
                LabeledContent(agentText("Connection service"), value: agentText(model.control.serviceHealth.rawValue))
            }
        }
    }
}

struct AgentDevicesView: View {
    let model: AgentState

    var body: some View {
        List {
            let state = model.control.sessions.first.map { SessionState.connected($0.session) } ?? .disconnected
            let label = agentText(model.control.sessions.isEmpty ? "Disconnected" : "Connected")
            SDConnectionIndicator(state: state, label: label)
            AgentPairingSection(state: model)
            ForEach(model.pairing.devices) { device in
                AgentTrustedDevice(peer: device, pairing: model.pairing, control: model.control)
            }
            AgentControlSection(state: model)
            if model.deviceReadFailed {
                let retry: () -> Void = { Task { await model.refreshDevices() } }
                SDErrorState(agentText("Could not load devices"), message: agentText("Try again."),
                             retryLabel: agentText("Retry"), retry: retry)
            } else if model.knownDevices.isEmpty, model.pairing.devices.isEmpty {
                let message = agentText("Enable pairing to add a trusted device.")
                SDEmptyState(agentText("No known devices"), message: message,
                             symbol: "desktopcomputer")
                    .accessibilityIdentifier("agent-empty-devices")
            }
            ForEach(model.knownDevices) { device in
                DisclosureGroup(device.displayName) {
                    let presentation = SDDevicePresentation(device: device, state: .disconnected)
                    SDDeviceCard(presentation, statusLabel: agentText("Disconnected"))
                    LabeledContent(agentText("Trust"), value: trustDescription(device.id))
                }
            }
        }
        .task {
            await model.refreshDevices()
            await model.pairing.refresh()
        }
    }

    private func trustDescription(_ id: SoftDeckModels.DeviceID) -> String {
        switch model.knownTrust[id] {
        case .trusted: agentText("Trusted")
        case .revoked: agentText("Revoked")
        default: agentText("Unverified")
        }
    }
}
