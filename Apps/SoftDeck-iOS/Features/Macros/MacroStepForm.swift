import SoftDeckModels
import SoftDeckNetworking
import SwiftUI

struct MacroStepForm: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MacroStepDraft
    @State private var issue = false
    @State private var resources: [ResourceSummary] = []
    let library: LibraryModel
    let macroID: MacroID?
    let apply: (MacroStep) -> Void

    init(step: MacroStep?, library: LibraryModel, macroID: MacroID?, apply: @escaping (MacroStep) -> Void) {
        _draft = State(initialValue: MacroStepDraft(step))
        self.library = library
        self.macroID = macroID
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker(localized("Step Type"), selection: $draft.kind) {
                    ForEach(MacroStepKind.allCases) { Text(localized($0.rawValue)).tag($0) }
                }
                .accessibilityIdentifier("macro-step-type")
                Toggle(localized("Enabled"), isOn: $draft.enabled)
                fields
                if issue {
                    Text(localized("Complete this step’s configuration.")).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized("Macro Step"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(localized("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Apply")) {
                        do {
                            try apply(draft.build())
                            dismiss()
                        } catch { issue = true }
                    }.accessibilityIdentifier("macro-step-apply")
                }
            }
        }
    }

    @ViewBuilder private var fields: some View {
        switch draft.kind {
        case .delay:
            Stepper(localized("Delay: %lld milliseconds", draft.milliseconds), value: $draft.milliseconds,
                    in: 100 ... 60000, step: 100)
        case .audio:
            Picker(localized("Mac audio action"), selection: $draft.audio) {
                ForEach(ControlAudioAction.allCases, id: \.self) { audio in
                    Text(localized("deck.audio.\(audio.rawValue)")).tag(audio)
                }
            }
        case .resource:
            Button(localized("Get Approved Resources")) {
                Task {
                    do { resources = try await library.control.requestResources(); issue = false }
                    catch { resources = []; issue = true }
                }
            }
            if draft.resource != nil { Text(localized("A resource is assigned.")) }
            ForEach(resources) { entry in
                Button(entry.name) {
                    draft.resource = ResourceBinding(agentID: entry.agentID, resourceID: entry.id, mode: .open)
                }
                .disabled(!entry.modes.contains(.open))
            }
        case .plugin:
            Picker(localized("Plugin Action"), selection: $draft.plugin) {
                Text(localized("No action")).tag(PluginActionReference?.none)
                ForEach(library.plugins.choices.filter(\.operation.allowedInMacro)) { item in
                    Text(verbatim: item.title).tag(Optional(item.reference))
                }
            }
            TextField(localized("Optional result variable"), text: $draft.integrationOutput)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        case .integration:
            Picker(localized("Integration"), selection: $draft.integration) {
                Text(localized("No action")).tag(nil as IntegrationID?)
                ForEach(library.integrations.definitions) { item in
                    Text(verbatim: item.name).tag(Optional(item.id))
                }
            }
            TextField(localized("Optional result variable"), text: $draft.integrationOutput)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        case .navigation:
            MacroNavigationPicker(selection: $draft.navigation, profiles: library.profiles)
        case .nested:
            Picker(localized("Macro"), selection: $draft.child) {
                Text(localized("Choose a Macro")).tag(nil as MacroID?)
                ForEach(library.macros.definitions.filter { $0.id != macroID }) { macro in
                    Text(macro.name).tag(Optional(macro.id))
                }
            }
        case .notify:
            TextField(localized("Message"), text: $draft.message)
        case .variable:
            valueFields
        case .condition, .repeatWhile, .wait:
            conditionFields
        case .repeatSteps, .parallel:
            if draft.kind == .repeatSteps {
                loopCount
            }
            children(localized("Steps"), steps: $draft.children)
        case .stop: EmptyView()
        }
    }

    @ViewBuilder
    private var valueFields: some View {
        TextField(localized("Variable Name"), text: $draft.key).textInputAutocapitalization(.never)
        Picker(localized("Value Type"), selection: $draft.scalar) {
            ForEach(MacroScalar.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
        }
        switch draft.scalar {
        case .boolean: Toggle(localized("True"), isOn: $draft.boolean)
        case .integer: TextField(localized("Value"), value: $draft.integer, format: .number)
        case .string: TextField(localized("Value"), text: $draft.text)
        }
    }

    @ViewBuilder private var conditionFields: some View {
        Picker(localized("Condition"), selection: $draft.condition) {
            ForEach(MacroConditionChoice.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
        }
        if draft.condition == .variable {
            valueFields
        }
        if draft.kind == .condition {
            children(localized("If True"), steps: $draft.children)
            children(localized("Otherwise"), steps: $draft.fallback)
        } else if draft.kind == .repeatWhile {
            loopCount
            children(localized("Steps"), steps: $draft.children)
        } else {
            Stepper(localized("Timeout: %lld seconds", draft.milliseconds / 1000), value: $draft.milliseconds,
                    in: 1000 ... 60000, step: 1000)
        }
    }

    private var loopCount: some View {
        Stepper(localized("Iterations: %lld", draft.iterations), value: $draft.iterations,
                in: 1 ... MacroDefinition.maximumLoopIterations)
    }

    private func children(_ title: String, steps: Binding<[MacroStep]>) -> some View {
        NavigationLink(title) {
            List { MacroStepRows(steps: steps, library: library, macroID: macroID) }.navigationTitle(title)
        }
        .accessibilityValue(steps.wrappedValue.count.formatted())
    }
}
