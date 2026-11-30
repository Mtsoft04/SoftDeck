import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI

struct StudioMacros: View {
    private struct Item: Identifiable {
        let id = UUID()
        let existing: MacroDefinition?
    }

    let studio: StudioController
    let agent: AgentState
    @State private var definitions: [MacroDefinition] = []
    @State private var item: Item?

    var body: some View {
        List {
            Button(agentText("New Macro")) { item = Item(existing: nil) }
            ForEach(definitions) { entry in
                Button {
                    item = Item(existing: entry)
                } label: {
                    LabeledContent(entry.name, value: agentText("%lld steps", entry.steps.count))
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(item: $item) { selection in
            StudioMacroForm(existing: selection.existing, studio: studio, agent: agent) {
                await reload()
            }
        }
        .task { await reload() }
    }

    private func reload() async {
        definitions = await (try? studio.store?.macros()) ?? []
    }
}

private struct StudioMacroForm: View {
    let existing: MacroDefinition?
    let studio: StudioController
    let agent: AgentState
    let changed: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var steps: [MacroStep] = []
    @State private var delay = 1000
    @State private var message = ""
    @State private var error = false

    var body: some View {
        Form {
            TextField(agentText("Name"), text: $name)
            Section(agentText("Steps")) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, item in
                    HStack {
                        Text(stepLabel(item))
                        Spacer()
                        Button { move(index, -1) } label: { Image(systemName: "arrow.up") }
                            .accessibilityLabel(agentText("Move Up")).disabled(index == 0)
                        Button { move(index, 1) } label: { Image(systemName: "arrow.down") }
                            .accessibilityLabel(agentText("Move Down")).disabled(index == steps.count - 1)
                        Button(role: .destructive) { steps.remove(at: index) } label: { Image(systemName: "trash") }
                            .accessibilityLabel(agentText("Delete"))
                    }
                }
            }
            Stepper(agentText("Delay: %lld milliseconds", delay), value: $delay, in: 100 ... 5000, step: 100)
            Button(agentText("Add Delay")) { append(.delay(.milliseconds(delay))) }
            Menu(agentText("Add Resource")) {
                ForEach(agent.desktopResources.entries.filter { $0.agentID == agent.identity?.device.id }) { item in
                    Button(item.name) {
                        do {
                            let binding = try ResourceBinding(agentID: item.agentID, resourceID: item.id, mode: .open)
                                .action()
                            append(.executeAction(binding))
                        } catch { self.error = true }
                    }
                }
            }
            TextField(agentText("Message"), text: $message)
            Button(agentText("Add Message")) { append(.notify(message)) }.disabled(message.isEmpty)
            Button(agentText("Add Stop")) { append(.stop) }
            if error {
                Text(agentText("Could not save this Macro.")).foregroundStyle(.orange)
            }
            HStack {
                Button(agentText("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(agentText("Save")) { Task { await save() } }.keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .frame(width: 490, height: 520)
        .onAppear {
            name = existing?.name ?? ""
            steps = existing?.steps ?? []
        }
    }

    private func append(_ body: MacroStep) {
        guard steps.count < MacroDefinition.maximumDefinedSteps else { return }
        steps.append(.identified(id: MacroStepID(), enabled: true, step: body))
    }

    private func move(_ index: Int, _ offset: Int) {
        guard steps.indices.contains(index + offset) else { return }
        steps.swapAt(index, index + offset)
    }

    private func stepLabel(_ step: MacroStep) -> String {
        switch step {
        case let .identified(_, _, body): stepLabel(body)
        case .delay: agentText("Delay")
        case .notify: agentText("Message")
        case let .executeAction(action) where ResourceBinding(action) != nil:
            agent.desktopResources.entries.first { $0.id == ResourceBinding(action)?.resourceID }?.name
                ?? agentText("Unavailable Resource")
        case .stop: agentText("Stop Macro")
        default: agentText("Configured Step")
        }
    }

    private func save() async {
        do {
            guard let store = studio.store else { return }
            let defaultPolicy = try ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(60)))
            let policy = existing?.executionPolicy ?? defaultPolicy
            let macro = try MacroDefinition(
                id: existing?.id ?? MacroID(), name: name, steps: steps,
                executionPolicy: policy, failurePolicy: existing?.failurePolicy ?? .stopOnFailure,
                metadata: existing?.metadata ?? .init(), variables: existing?.variables ?? .init()
            )
            try await store.saveMacroDraft(macro, expectedRevision: existing?.metadata.revision)
            await changed()
            dismiss()
        } catch { self.error = true }
    }
}

struct StudioIntegrations: View {
    private struct Draft: Identifiable {
        let id = UUID()
        let value: IntegrationDefinition
    }

    let studio: StudioController
    @State private var values: [IntegrationDefinition] = []
    @State private var draft: Draft?

    var body: some View {
        List {
            Button(agentText("New Integration")) {
                var value = IntegrationDefinition()
                value.enabled = false
                draft = Draft(value: value)
            }
            ForEach(values) { item in
                Button {
                    draft = Draft(value: item)
                } label: {
                    LabeledContent(item.name, value: studioIntegrationName(item.kind))
                }.buttonStyle(.plain)
            }
        }
        .sheet(item: $draft) { item in
            StudioIntegrationForm(value: item.value, studio: studio) { await reload() }
        }
        .task { await reload() }
    }

    private func reload() async {
        values = await (try? studio.store?.integrations()) ?? []
    }
}

private struct StudioIntegrationForm: View {
    let value: IntegrationDefinition
    let studio: StudioController
    let changed: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = IntegrationDefinition()
    @State private var error = false

    var body: some View {
        Form {
            TextField(agentText("Name"), text: $draft.name)
            Picker(agentText("Integration type"), selection: $draft.kind) {
                ForEach(IntegrationKind.allCases, id: \.self) { kind in
                    Text(studioIntegrationName(kind)).tag(kind)
                }
            }
            if let endpoint = draft.kind.officialEndpoint {
                Text(verbatim: endpoint)
            } else {
                TextField(agentText("HTTPS URL"), text: $draft.endpoint)
            }
            if draft.kind.isAI {
                TextField(agentText("Provider model ID"), text: $draft.providerModel)
                TextField(agentText("Instructions"), text: $draft.instruction)
                Stepper(agentText("Max output tokens: %lld", draft.tokenLimit),
                        value: $draft.tokenLimit, in: 1 ... 4096)
            } else {
                Picker(agentText("Request method"), selection: $draft.method) {
                    ForEach(IntegrationMethod.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .disabled(draft.kind == .webhook)
            }
            TextField(agentText(draft.kind.isAI ? "Prompt" : "Request body"), text: $draft.body, axis: .vertical)
            TextField(agentText("JSON response path"), text: $draft.responsePath)
            if error {
                Text(agentText("Could not save this Integration.")).foregroundStyle(.orange)
            }
            HStack {
                Button(agentText("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(agentText("Save")) { Task { await save() } }.keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .frame(width: 495, height: 460)
        .onAppear { draft = value }
        .onChange(of: draft.kind) { _, kind in
            if kind == .webhook {
                draft.method = .post
            }
        }
    }

    private func save() async {
        do {
            guard let store = studio.store else { return }
            _ = try IntegrationEndpoint(draft.kind.officialEndpoint ?? draft.endpoint)
            draft.enabled = false
            draft.credential = nil
            try draft.validate()
            _ = try await store.saveIntegration(draft, expectedRevision: value.revision == 0 ? nil : value.revision)
            await changed()
            dismiss()
        } catch { self.error = true }
    }
}

private func studioIntegrationName(_ kind: IntegrationKind) -> String {
    switch kind {
    case .rest: agentText("REST API")
    case .webhook: agentText("Outbound Webhook")
    case .openAI: "OpenAI"
    case .gemini: "Google Gemini"
    case .claude: "Anthropic Claude"
    case .compatible: agentText("Responses-compatible endpoint")
    }
}
