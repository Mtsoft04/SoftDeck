import Foundation
import SoftDeckCore
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SwiftUI

struct MacroEditor: View {
    @Environment(\.dismiss) private var dismiss
    let library: LibraryModel
    let original: MacroDefinition?
    @State private var name: String
    @State private var enabled: Bool
    @State private var favorite: Bool
    @State private var description: String
    @State private var timeout: Int
    @State private var failurePolicy: MacroFailurePolicy
    @State private var steps: [MacroStep]
    @State private var undo: [[MacroStep]] = []
    @State private var redo: [[MacroStep]] = []
    @State private var issue: String?
    @State private var saving = false
    @State private var confirmDiscard = false

    init(library: LibraryModel, original: MacroDefinition?) {
        self.library = library
        self.original = original
        _name = State(initialValue: original?.name ?? "")
        _enabled = State(initialValue: original?.metadata.enabled ?? true)
        _favorite = State(initialValue: original?.metadata.favorite ?? false)
        _description = State(initialValue: original?.metadata.description ?? "")
        _timeout = State(initialValue: original.map { max(1, Int($0.executionPolicy.timeout.limit.components.seconds)) }
            ?? 60)
        _failurePolicy = State(initialValue: original?.failurePolicy ?? .stopOnFailure)
        _steps = State(initialValue: original?.steps ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                properties
                Section(localized("Macro Steps")) {
                    MacroStepRows(steps: editedSteps, library: library, macroID: original?.id)
                    HStack {
                        Button(localized("Undo")) { undoStep() }.disabled(undo.isEmpty)
                        Button(localized("Redo")) { redoStep() }.disabled(redo.isEmpty)
                    }
                    .buttonStyle(.borderless)
                }
                if let issue {
                    Text(issue).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized(original == nil ? "New Macro" : "Edit Macro"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { close() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Save")) { Task { await save() } }
                        .disabled(saving || steps.isEmpty).accessibilityIdentifier("macro-save")
                }
            }
            .confirmationDialog(localized("Discard Changes?"), isPresented: $confirmDiscard) {
                Button(localized("Discard"), role: .destructive) { dismiss() }
            }
        }
        .interactiveDismissDisabled(isDirty || saving)
    }

    private var properties: some View {
        Section {
            TextField(localized("Macro Name"), text: $name).accessibilityIdentifier("macro-name")
            TextField(localized("Description"), text: $description, axis: .vertical)
            Toggle(localized("Enabled"), isOn: $enabled)
            Toggle(localized("Favorites"), isOn: $favorite)
            Stepper(localized("Timeout: %lld seconds", timeout), value: $timeout, in: 1 ... 600)
            Picker(localized("On Failure"), selection: $failurePolicy) {
                Text(localized("Stop Macro")).tag(MacroFailurePolicy.stopOnFailure)
                Text(localized("Continue with Next Step")).tag(MacroFailurePolicy.continueOnFailure)
            }
        }
    }

    private var isDirty: Bool {
        name != (original?.name ?? "") || description != (original?.metadata.description ?? "")
            || enabled != (original?.metadata.enabled ?? true) || favorite != (original?.metadata.favorite ?? false)
            || steps != (original?.steps ?? []) || failurePolicy != (original?.failurePolicy ?? .stopOnFailure)
            || timeout != (original.map { Int($0.executionPolicy.timeout.limit.components.seconds) } ?? 60)
    }

    private var editedSteps: Binding<[MacroStep]> {
        Binding(get: { steps }, set: { next in
            undo = Array((undo + [steps]).suffix(20))
            redo = []
            steps = next
        })
    }

    private func undoStep() {
        guard let before = undo.popLast() else { return }
        redo.append(steps)
        steps = before
    }

    private func redoStep() {
        guard let after = redo.popLast() else { return }
        undo.append(steps)
        steps = after
    }

    private func close() {
        if isDirty {
            confirmDiscard = true
        } else {
            dismiss()
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            var metadata = original?.metadata ?? MacroMetadata()
            metadata.enabled = enabled
            metadata.favorite = favorite
            metadata.description = description
            let policy = try ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(timeout)),
                                             retry: original?.executionPolicy.retry)
            let macro = try MacroDefinition(
                id: original?.id ?? MacroID(), name: name, steps: steps, executionPolicy: policy,
                failurePolicy: failurePolicy, metadata: metadata, variables: original?.variables ?? .init()
            )
            if metadata.enabled {
                let existing = try await library.store.macros().filter { $0.id != macro.id }
                _ = try MacroExecutionPlan(root: macro.id, definitions: existing + [macro],
                                           classify: MacroController.classify)
            }
            try await library.store.saveMacroDraft(macro, expectedRevision: original?.metadata.revision)
            try await library.macros.refresh()
            dismiss()
        } catch {
            issue = localized("Check the macro name, steps, dependencies and timeout.")
        }
    }
}

struct MacroStepRows: View {
    private struct Edit: Identifiable {
        let id = UUID()
        let index: Int?
        let step: MacroStep?
    }

    @Binding var steps: [MacroStep]
    let library: LibraryModel
    let macroID: MacroID?
    @State private var edit: Edit?

    var body: some View {
        ForEach(steps.indices, id: \.self) { index in
            Button {
                edit = Edit(index: index, step: steps[index])
            } label: {
                Label(stepTitle(steps[index]), systemImage: "list.number")
            }
            .contextMenu { controls(index) }
        }
        Button(localized("Add Step")) { edit = Edit(index: nil, step: nil) }
            .accessibilityIdentifier("macro-add-step")
            .sheet(item: $edit) { item in
                MacroStepForm(step: item.step, library: library, macroID: macroID) { step in
                    var copy = steps
                    if let index = item.index, copy.indices.contains(index) {
                        copy[index] = step
                    } else {
                        copy.append(step)
                    }
                    steps = copy
                }
            }
    }

    @ViewBuilder private func controls(_ index: Int) -> some View {
        Button(localized("Move Up")) { move(index, offset: -1) }.disabled(index == 0)
        Button(localized("Move Down")) { move(index, offset: 1) }.disabled(index == steps.count - 1)
        Button(localized("Duplicate Step")) {
            var copy = steps
            copy.insert(steps[index].freshIDs(), at: index + 1)
            steps = copy
        }
        Button(localized("Delete Step"), role: .destructive) { steps.remove(at: index) }
    }

    private func move(_ index: Int, offset: Int) {
        guard steps.indices.contains(index + offset) else { return }
        steps.swapAt(index, index + offset)
    }
}

private func stepTitle(_ step: MacroStep) -> String {
    localized(MacroStepKind(step.node).rawValue)
}

private extension MacroStep {
    var node: MacroStep {
        if case let .identified(_, _, body) = self {
            return body
        }
        return self
    }

    func freshIDs() -> MacroStep {
        switch self {
        case let .identified(_, enabled, body): .identified(id: MacroStepID(), enabled: enabled, step: body.freshIDs())
        case let .branch(expression, yes, negative): .branch(expression, then: yes.map { $0.freshIDs() },
                                                             otherwise: negative.map { $0.freshIDs() })
        case let .conditional(condition, yes, negative):
            .conditional(condition: condition, then: yes.map { $0.freshIDs() },
                         otherwise: negative.map { $0.freshIDs() })
        case let .repeatSteps(count, body): .repeatSteps(count: count, steps: body.map { $0.freshIDs() })
        case let .repeatWhile(expression, limit, body):
            .repeatWhile(expression, limit: limit, steps: body.map { $0.freshIDs() })
        case let .parallelGroup(body): .parallelGroup(body.map { $0.freshIDs() })
        default: self
        }
    }
}

enum MacroStepKind: String, CaseIterable, Identifiable {
    case delay = "Delay", audio = "Mac audio action", navigation = "Local Navigation"
    case resource = "Desktop Resource"
    case integration = "External Integration", plugin = "Plugin Action"
    case condition = "Condition", repeatSteps = "Repeat", repeatWhile = "Repeat While", parallel = "Parallel"
    case variable = "Set Variable", nested = "Run Macro", wait = "Wait Until"
    case notify = "Show Message", stop = "Stop Macro"

    var id: Self {
        self
    }

    init(_ step: MacroStep) {
        self = switch step.node {
        case let .executeAction(action):
            if ResourceBinding(action) != nil {
                .resource
            } else if PluginActionReference(binding: action) != nil {
                .plugin
            } else if IntegrationID(binding: action) != nil {
                .integration
            } else {
                LocalNavigation(binding: action) == nil ? .audio : .navigation
            }
        case .delay: .delay
        case .setVariable: .variable
        case .runMacro: .nested
        case .waitUntil: .wait
        case .notify: .notify
        case .stop: .stop
        default: Self.flowKind(step.node)
        }
    }

    private static func flowKind(_ step: MacroStep) -> Self {
        switch step {
        case .branch, .conditional: .condition
        case .repeatSteps: .repeatSteps
        case .repeatWhile: .repeatWhile
        case .parallelGroup: .parallel
        default: .delay
        }
    }
}
