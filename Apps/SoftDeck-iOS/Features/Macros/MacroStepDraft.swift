import SoftDeckCore
import SoftDeckModels
import SoftDeckNetworking
import SwiftUI

enum MacroScalar: String, CaseIterable {
    case boolean = "Boolean", integer = "Integer", string = "Text"
}

enum MacroConditionChoice: String, CaseIterable {
    case always = "Always True", connected = "Agent Connected", previous = "Previous Step Succeeded"
    case variable = "Variable Equals", existing = "Existing Expression"
}

struct MacroStepDraft {
    let id: MacroStepID
    var kind: MacroStepKind
    var enabled = true
    var resource: ResourceBinding?
    var audio = ControlAudioAction.mute
    var navigation = LocalNavigation.home
    var milliseconds = 1000
    var iterations = 2
    var child: MacroID?
    var integration: IntegrationID?
    var plugin: PluginActionReference?
    var integrationOutput = ""
    var children: [MacroStep] = []
    var fallback: [MacroStep] = []
    var message = ""
    var key = ""
    var boolean = true
    var integer: Int64 = 0
    var text = ""
    var scalar = MacroScalar.boolean
    var condition = MacroConditionChoice.always
    var preservedExpression: MacroExpression = .literal(true)

    init(_ original: MacroStep?) {
        let body: MacroStep
        if case let .identified(id, enabled, step) = original {
            self.id = id
            self.enabled = enabled
            body = step
        } else {
            id = MacroStepID()
            body = original ?? .delay(.seconds(1))
        }
        kind = MacroStepKind(body)
        load(body)
    }

    private mutating func load(_ body: MacroStep) {
        switch body {
        case let .delay(value):
            milliseconds = Int(value.components.seconds * 1000 + value.components.attoseconds / 1_000_000_000_000_000)
        case let .executeAction(binding):
            resource = ResourceBinding(binding)
            integration = IntegrationID(binding: binding)
            plugin = PluginActionReference(binding: binding)
            integrationOutput = IntegrationID.outputVariable(for: binding)
                ?? PluginActionReference.outputVariable(for: binding) ?? ""
            if let control = ControlAudioAction(bindingID: binding.typeID.rawValue) {
                audio = control
            }
            if let local = LocalNavigation(binding: binding) {
                navigation = local
            }
        case let .setVariable(name, value):
            key = name
            setScalar(value)
        case let .runMacro(id): child = id
        case let .waitUntil(expression, wait, _):
            read(expression)
            milliseconds = wait
        case let .notify(text): message = text
        default: loadFlow(body)
        }
    }

    private mutating func loadFlow(_ body: MacroStep) {
        switch body {
        case let .conditional(rule, yes, negative):
            read(.compare(.variable(rule.key), .equals, .value(rule.equals)))
            children = yes
            fallback = negative
        case let .branch(expression, yes, negative):
            read(expression)
            children = yes
            fallback = negative
        case let .repeatSteps(count, steps):
            iterations = count
            children = steps
        case let .repeatWhile(expression, limit, steps):
            read(expression)
            iterations = limit
            children = steps
        case let .parallelGroup(steps): children = steps
        default: break
        }
    }

    private mutating func read(_ expression: MacroExpression) {
        preservedExpression = expression
        switch expression {
        case .connected: condition = .connected
        case .previousStepSucceeded: condition = .previous
        case .literal(true): condition = .always
        case let .compare(.variable(name), .equals, .value(value)):
            condition = .variable
            key = name
            setScalar(value)
        default: condition = .existing
        }
    }

    private mutating func setScalar(_ value: ConfigurationValue) {
        switch value {
        case let .boolean(value): scalar = .boolean; boolean = value
        case let .integer(value): scalar = .integer; integer = value
        case let .string(value): scalar = .string; text = value
        }
    }

    private var value: ConfigurationValue {
        switch scalar {
        case .boolean: .boolean(boolean)
        case .integer: .integer(integer)
        case .string: .string(text)
        }
    }

    private var expression: MacroExpression {
        switch condition {
        case .always: .literal(true)
        case .connected: .connected
        case .previous: .previousStepSucceeded
        case .variable: .compare(.variable(key), .equals, .value(value))
        case .existing: preservedExpression
        }
    }

    func build() throws -> MacroStep {
        let node: MacroStep
        switch kind {
        case .delay: node = .delay(.milliseconds(milliseconds))
        case .audio:
            node = try audioStep()
        case .resource:
            guard let resource else { throw MacroRuntimeError.invalidAction }
            node = try .executeAction(resource.action())
        case .navigation: node = try .executeAction(navigation.binding(order: 0))
        case .variable: node = .setVariable(name: key, value: value)
        case .nested:
            guard let child else { throw DomainError.missingMacro }
            node = .runMacro(child)
        case .wait: node = .waitUntil(expression, milliseconds: milliseconds, pollingMilliseconds: 250)
        case .notify: node = .notify(message)
        case .stop: node = .stop
        default: node = try flowNode()
        }
        let step = MacroStep.identified(id: id, enabled: enabled, step: node)
        let policy = try ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(600)))
        _ = try MacroDefinition(id: MacroID(), name: "Step", steps: [step], executionPolicy: policy,
                                failurePolicy: .stopOnFailure)
        return step
    }

    private func pluginStep() throws -> MacroStep {
        guard let plugin else { throw PluginFailure.missingConfiguration }
        return try .executeAction(plugin.binding(order: 0, output: integrationOutput.isEmpty ? nil : integrationOutput))
    }

    private func integrationStep() throws -> MacroStep {
        guard let integration else { throw MacroRuntimeError.invalidAction }
        return try .executeAction(integration.binding(
            order: 0, output: integrationOutput.isEmpty ? nil : integrationOutput
        ))
    }

    private func audioStep() throws -> MacroStep {
        guard let type = ActionTypeID(rawValue: audio.bindingID) else { throw DomainError.invalidBindings }
        let binding = try ActionBinding(id: ActionBindingID(), typeID: type, trigger: .press,
                                        configuration: .init(), executionOrder: 0, isEnabled: true)
        return .executeAction(binding)
    }

    private func flowNode() throws -> MacroStep {
        switch kind {
        case .integration: try integrationStep()
        case .plugin: try pluginStep()
        case .condition: .branch(expression, then: children, otherwise: fallback)
        case .repeatSteps: .repeatSteps(count: iterations, steps: children)
        case .repeatWhile: .repeatWhile(expression, limit: iterations, steps: children)
        case .parallel: .parallelGroup(children)
        default: throw DomainError.invalidMacro
        }
    }
}

struct MacroNavigationPicker: View {
    @Binding var selection: LocalNavigation
    let profiles: [ProfileSummary]

    var body: some View {
        Picker(localized("Navigate To"), selection: $selection) {
            Text(localized("Home")).tag(LocalNavigation.home)
            Text(localized("Back")).tag(LocalNavigation.back)
            ForEach(profiles) { entry in
                Text(entry.profile.name).tag(LocalNavigation.profile(entry.id))
                ForEach(entry.decks) { deck in
                    Label("\(entry.profile.name) / \(deck.name)", systemImage: "square.grid.2x2")
                        .tag(LocalNavigation.deck(deck.id))
                }
                ForEach(entry.folders) { folder in
                    Label("\(entry.profile.name) / \(folder.name)", systemImage: "folder")
                        .tag(LocalNavigation.folder(folder.id))
                }
            }
        }
    }
}
