import Foundation
import SwiftUI

func agentText(_ key: String) -> String {
    String(localized: String.LocalizationValue(key))
}

func agentText(_ key: String, _ args: CVarArg...) -> String {
    String(format: agentText(key), locale: .current, arguments: args)
}

struct AgentMenu: View {
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    let model: AgentState
    let router: AgentRouter
    let activate: () -> Void
    let quit: () -> Void

    var body: some View {
        Text(model.configuration.displayName)
        Text(agentText("Agent status: %@", agentText(model.status.rawValue)))
        Text(agentText("Connected devices: %lld", model.connectedDeviceCount))
        Text(agentText("Version %@", model.configuration.version.displayName))
        if model.pairing.isOpen {
            Text(agentText("Pairing is open"))
        }
        let granted = model.permissionStatus.values.filter { $0 == .granted }.count
        Text(agentText("Permissions verified: %lld", granted))
        Text(agentText("Available capabilities: %lld", model.availableCapabilities))

        Divider()

        destination("Open Dashboard", .overview)
        Button(agentText("Open Studio")) {
            activate()
            openWindow(id: AgentRouter.studio)
        }
        .accessibilityIdentifier("agent-open-studio")
        Button(agentText("Open Settings")) {
            activate()
            openSettings()
        }
        destination("Manage Devices", .devices)
        destination("Review Permissions", .permissions)
        destination("View Applications", .applications)
        destination("Open Diagnostics", .diagnostics)
        destination("View Logs", .logs)
        Divider()

        AgentLifecycleButtons(model: model)
        Button(agentText("Emergency stop"), role: .destructive) { model.emergencyStop() }
            .disabled(model.localActions.stopped)
        Divider()
        Button(agentText("Quit"), action: quit)
            .keyboardShortcut("q")
    }

    private func destination(_ title: String, _ destination: AgentDestination) -> some View {
        Button(agentText(title)) {
            router.destination = destination
            activate()
            openWindow(id: AgentRouter.dashboard)
        }
    }
}

struct AgentLifecycleButtons: View {
    let model: AgentState

    var body: some View {
        Button(agentText("Start Agent")) { Task { await model.start() } }
            .disabled(model.bootstrapper.phase != .ready || model.status.isRunning || model.status.isTransitioning)
        Button(agentText("Stop Agent"), action: model.stop)
            .disabled(model.status == .stopped || model.status.isTransitioning)
        Button(agentText("Restart Agent")) { Task { await model.restart() } }
            .disabled(model.bootstrapper.phase != .ready || model.status.isTransitioning)
    }
}
