import AppKit
import SoftDeckActions
import SoftDeckCore
import SoftDeckDesignSystem
import SwiftUI

struct AgentApplicationsView: View {
    let model: AgentState
    @State private var query = ""
    @State private var runningOnly = false

    var body: some View {
        let registry = model.registry
        let matching = registry.catalog.search(query).filter { !runningOnly || registry.running.contains($0.id) }
        List {
            LocalActionHistory(model: model)
            if registry.isRefreshing {
                SDSpinner(agentText("Scanning application folders"))
            } else if registry.health == .failed || registry.catalog.unreadableRoots > 0 {
                SDBanner(agentText("Some applications could not be read"), tone: .warning)
            } else if matching.isEmpty {
                SDEmptyState(agentText("No matching applications"), message: agentText("Try another search."))
            }
            ForEach(matching) { app in
                ApplicationRow(app: app, model: model, running: registry.running.contains(app.id))
            }
        }
        .searchable(text: $query, prompt: agentText("Search applications"))
        .toolbar {
            Toggle(agentText("Running only"), isOn: $runningOnly)
            Button {
                Task { await model.refreshApplications() }
            } label: {
                Label(agentText("Refresh applications"), systemImage: "arrow.clockwise")
            }
            .disabled(!model.status.isRunning || registry.isRefreshing)
        }
    }
}

private struct ApplicationRow: View {
    let app: DesktopApplication
    let model: AgentState
    let running: Bool
    @State private var icon: NSImage?
    @State private var confirmingQuit = false

    var body: some View {
        DisclosureGroup {
            LabeledContent(agentText("Bundle identifier"), value: app.bundleIdentifier ?? agentText("Unavailable"))
            LabeledContent(agentText("Version"), value: app.version ?? agentText("Unknown"))
            LabeledContent(agentText("Category"), value: app.category ?? agentText("Unknown"))
            let listedArchitectures = app.architectures.joined(separator: ", ")
            let architecture = listedArchitectures.isEmpty ? agentText("Unknown") : listedArchitectures
            LabeledContent(agentText("Architecture"), value: architecture)
            Menu(agentText("Local actions")) {
                ForEach(LocalApplicationAction.allCases) { action in
                    Button(agentText(action.rawValue)) {
                        if action == .quit {
                            confirmingQuit = true
                        } else {
                            model.localActions.perform(action, selected: app, on: model)
                        }
                    }
                    .disabled(action != .launch && !running)
                }
            }
            .disabled(app.bundleIdentifier == nil || !model.status.isRunning
                || model.localActions.stopped || model.localActions.busy)
            .accessibilityIdentifier("agent-local-actions")
        } label: {
            HStack {
                if let icon {
                    Image(nsImage: icon).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                }
                Text(app.name)
                if running {
                    SDBadge(agentText("Running"), tone: .success)
                }
            }
        }
        .task(id: app.id) { icon = model.icons.icon(for: app.id) }
        .confirmationDialog(agentText("Request this app to quit?"), isPresented: $confirmingQuit) {
            Button(agentText("Request quit locally"), role: .destructive) {
                model.localActions.perform(.quit, selected: app, on: model)
            }
        } message: {
            Text(app.name)
        }
    }
}

private struct LocalActionHistory: View {
    let model: AgentState
    @State private var volume = 50.0
    @State private var clearingHistory = false

    var body: some View {
        Section(agentText("Local execution")) {
            if model.localActions.stopped {
                Button(agentText("Resume local execution")) {
                    Task { await model.localActions.resume() }
                }
                .disabled(!model.status.isRunning || model.localActions.busy)
            } else {
                Button(agentText("Emergency stop"), role: .destructive) { model.emergencyStop() }
                    .accessibilityIdentifier("agent-action-stop")
            }
            if model.localActions.busy {
                ProgressView(agentText("Local action running"))
            }
            DisclosureGroup(agentText("Output audio")) {
                Slider(value: $volume, in: 0 ... 100, step: 1) {
                    Text(agentText("Target volume"))
                }
                LabeledContent(agentText("Target volume"), value: Int(volume).formatted() + "%")
                if case let .volume(percent) = model.localActions.audioObservation {
                    LabeledContent(agentText("Last observed volume"), value: percent.formatted() + "%")
                } else if case let .mute(muted) = model.localActions.audioObservation {
                    Text(agentText(muted ? "Output was muted" : "Output was unmuted"))
                }
                Menu(agentText("Audio actions")) {
                    ForEach(LocalAudioAction.allCases) { action in
                        Button(agentText(action.rawValue)) {
                            model.localActions.performAudio(action, percentage: Int(volume), on: model)
                        }
                    }
                }
            }
            .disabled(!model.status.isRunning || model.localActions.stopped || model.localActions.busy)
            if !model.localActions.history.isEmpty {
                DisclosureGroup(agentText("Execution history")) {
                    Button(agentText("Clear execution history"), role: .destructive) { clearingHistory = true }
                        .disabled(model.localActions.busy)
                    ForEach(model.localActions.history) { entry in
                        let kind = LocalApplicationAction.allCases.first { $0.typeID == entry.action }
                        let audio = LocalAudioAction.allCases.first { $0.typeID == entry.action }
                        let title = agentText(kind?.rawValue ?? audio?.rawValue ?? "Local actions")
                        let status = entry.failure.map { "localAction.error.\($0.rawValue)" }
                            ?? "localAction.status.\(entry.status.rawValue)"
                        LabeledContent(title, value: agentText(status))
                        Text(entry.finishedAt.formatted()).font(.caption)
                    }
                }
            }
        }
        .confirmationDialog(agentText("Clear execution history?"), isPresented: $clearingHistory) {
            Button(agentText("Clear execution history"), role: .destructive) {
                Task { await model.localActions.clearHistory() }
            }
        }
    }
}

struct AgentPermissionsView: View {
    let model: AgentState

    var body: some View {
        List(AgentPermission.allCases) { permission in
            let status = model.permissionStatus[permission] ?? .unknown
            VStack(alignment: .leading, spacing: SDSpacing.small.rawValue) {
                LabeledContent(agentText(permission.rawValue), value: agentText(status.rawValue))
                    .sdTypography(.headline)
                Text(agentText(permission.explanation))
                if permission != .automation {
                    Text(agentText("Open System Settings → Privacy & Security to review access."))
                        .foregroundStyle(.secondary)
                    if permission == .screenRecording {
                        Text(agentText("macOS may require quitting and reopening the Agent after a change."))
                            .foregroundStyle(.secondary)
                    }
                    Button(agentText("Request access")) { model.requestPermission(permission) }
                        .disabled(status == .granted)
                }
            }
            .padding(.vertical, SDSpacing.small.rawValue)
        }
        .toolbar { Button(agentText("Refresh permissions"), action: model.refreshPermissions) }
    }
}

struct AgentCapabilitiesView: View {
    let model: AgentState
    @State private var filter: CapabilityAvailability?

    var body: some View {
        VStack {
            Picker(agentText("Availability"), selection: $filter) {
                Text(agentText("All")).tag(nil as CapabilityAvailability?)
                ForEach(CapabilityAvailability.allCases) { value in
                    Text(agentText(value.rawValue)).tag(Optional(value))
                }
            }
            .padding(.horizontal)
            .accessibilityIdentifier("agent-capability-filter")
            let matches = AgentCapability.allCases.filter {
                filter == nil || (filter == .planned ? $0 != .discovery : model.capability($0) == filter)
            }
            List {
                if matches.isEmpty {
                    SDEmptyState(agentText("No matching capabilities"), message: agentText("Choose another filter."))
                }
                ForEach(matches) { capability in
                    let status = model.capability(capability)
                    VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
                        LabeledContent(agentText(capability.rawValue), value: agentText(status.rawValue))
                            .sdTypography(.headline)
                        Text(agentText(capability.category.rawValue) + " · " + agentText(capability.implementation))
                        if let permission = capability.permission {
                            Text(agentText("Required permission: %@", agentText(permission.rawValue)))
                        }
                        if capability != .discovery {
                            let reason = agentText("Remote execution is unavailable in this version.")
                            Text(reason).foregroundStyle(.secondary)
                        } else if status == .unavailable {
                            Text(agentText("Start the Agent to scan application folders.")).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, SDSpacing.small.rawValue)
                }
            }
        }
    }
}

struct AgentDiagnosticsView: View {
    let model: AgentState
    let router: AgentRouter
    @State private var copied = false
    @State private var preview = false
    @State private var report = ""

    var body: some View {
        List {
            Section(agentText("Security Center")) {
                LabeledContent(agentText("Active sessions"), value: model.control.sessions.count.formatted())
                LabeledContent(agentText("Control Connection"), value: agentText(model.control.serviceHealth.rawValue))
                Button(agentText("Manage Devices")) { router.destination = .devices }
                Button(agentText("Review Permissions")) { router.destination = .permissions }
                Button(agentText("View Logs")) { router.destination = .logs }
                Button(agentText("Emergency stop"), role: .destructive) { model.emergencyStop() }
                    .disabled(model.localActions.stopped)
            }
            ForEach(model.diagnostics) { item in
                LabeledContent(agentText(item.id.rawValue), value: agentText(item.health.rawValue))
            }
            LabeledContent(agentText("Architecture"), value: model.system.architecture)
            LabeledContent(agentText("Processors"), value: model.system.processors.formatted())
            LabeledContent(agentText("Memory"), value: model.system.memory.formatted(.byteCount(style: .memory)))
        }
        .toolbar {
            Button(agentText("Preview diagnostic report")) {
                report = AgentDiagnosticsService.report(
                    model.diagnostics, version: model.configuration.version.version,
                    systemVersion: model.system.version, build: model.configuration.version.build,
                    architecture: model.system.architecture, activeSessions: model.control.sessions.count,
                    securityEvents: model.log.entries.count { $0.category == .security }
                )
                copied = false
                preview = true
            }
        }
        .sheet(isPresented: $preview) {
            VStack(alignment: .leading, spacing: 16) {
                ScrollView {
                    Text(verbatim: report).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    Button(agentText(copied ? "Copied" : "Copy diagnostic report")) { copied = copyAgentText(report) }
                    Spacer()
                    Button(agentText("Done")) { preview = false }
                }
            }
            .padding(24)
            .frame(minWidth: 440, minHeight: 320)
        }
    }
}

struct AgentLogsView: View {
    let log: AgentLog
    @State private var query = ""
    @State private var level: LogLevel?
    @State private var category: AgentLogCategory?
    @State private var selection: UUID?

    var body: some View {
        let entries = log.entries.reversed().filter {
            (level == nil || $0.level == level) && (category == nil || $0.category == category)
                && (query.isEmpty || agentText($0.message).localizedStandardContains(query))
        }
        VStack {
            HStack {
                Picker(agentText("Severity"), selection: $level) {
                    Text(agentText("All")).tag(nil as LogLevel?)
                    ForEach([LogLevel.debug, .info, .error], id: \.self) { level in
                        Text(agentText(level.rawValue)).tag(Optional(level))
                    }
                }
                Picker(agentText("Category"), selection: $category) {
                    Text(agentText("All")).tag(nil as AgentLogCategory?)
                    ForEach(AgentLogCategory.allCases) { category in
                        Text(agentText(category.rawValue)).tag(Optional(category))
                    }
                }
            }
            .padding(.horizontal)
            List(selection: $selection) {
                if entries.isEmpty {
                    let message = agentText("Only local app events appear here.")
                    SDEmptyState(agentText("No diagnostic entries"), message: message)
                }
                ForEach(entries) { entry in
                    VStack(alignment: .leading) {
                        Text(agentText(entry.message))
                        let time = entry.date.formatted(date: .abbreviated, time: .standard)
                        let detail = [time, agentText(entry.level.rawValue), agentText(entry.category.rawValue)]
                        Text(detail.joined(separator: " · ")).foregroundStyle(.secondary)
                    }
                    .tag(entry.id)
                }
            }
        }
        .searchable(text: $query, prompt: agentText("Search logs"))
        .toolbar {
            let selected = entries.first { $0.id == selection }
            Button(agentText("Copy entry")) {
                if let selected {
                    let fields = [
                        selected.date.formatted(), selected.level.rawValue,
                        selected.category.rawValue, agentText(selected.message),
                    ]
                    copyAgentText(fields.joined(separator: " · "))
                }
            }
            .disabled(selected == nil)
            Button(agentText("Clear app logs")) {
                log.clear()
                selection = nil
            }
            .disabled(log.entries.isEmpty)
        }
    }
}

@MainActor
@discardableResult
private func copyAgentText(_ text: String) -> Bool {
    NSPasteboard.general.clearContents()
    return NSPasteboard.general.setString(text, forType: .string)
}
