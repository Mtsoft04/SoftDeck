import SoftDeckModels

public enum MacroRuntimeError: Error, Equatable, Sendable {
    case unavailable, denied, invalidAction, invalidVariable, invalidParallelAction
    case budgetExceeded, timeout, waitExpired, interrupted, unknownOutcome, retryableRead, actionFailed
}

public enum MacroActionAccess: Equatable, Sendable {
    case local, remote, retryableRead
}

public struct MacroExecutionPlan: Sendable {
    public let root: MacroDefinition
    public let definitions: [MacroID: MacroDefinition]
    public let hasRemoteActions: Bool
    public let integrationIDs: Set<IntegrationID>
    public let pluginActions: Set<PluginActionReference>
    let access: [ActionBindingID: MacroActionAccess]

    public init(
        root: MacroID, definitions: [MacroDefinition],
        classify: @escaping (ActionBinding) -> MacroActionAccess?
    ) throws {
        guard definitions.count <= MacroDefinition.maximumDefinitions else { throw DomainError.invalidMacro }
        var indexed: [MacroID: MacroDefinition] = [:]
        for definition in definitions {
            guard indexed.updateValue(definition, forKey: definition.id) == nil else { throw DomainError.invalidMacro }
        }
        guard let initial = indexed[root], initial.metadata.enabled else { throw MacroRuntimeError.unavailable }
        try MacroGraph.validate(indexed)

        var reachable: [MacroID: MacroDefinition] = [:]
        var pending = [root]
        var inspection = MacroInspection(classify: classify)
        while let id = pending.popLast() {
            guard reachable[id] == nil else { continue }
            guard let definition = indexed[id], definition.metadata.enabled else { throw MacroRuntimeError.unavailable }
            reachable[id] = definition
            try inspection.inspect(definition.steps, parallel: false)
            pending.append(contentsOf: inspection.references)
            inspection.references.removeAll()
        }
        let actions = inspection.actions
        self.root = initial
        self.definitions = reachable
        access = actions
        integrationIDs = inspection.integrations
        pluginActions = inspection.plugins
        hasRemoteActions = actions.values.contains(.remote) || actions.values.contains(.retryableRead)
    }
}

private struct MacroInspection {
    let classify: (ActionBinding) -> MacroActionAccess?
    var actions: [ActionBindingID: MacroActionAccess] = [:]
    var references: Set<MacroID> = []
    var integrations: Set<IntegrationID> = []
    var plugins: Set<PluginActionReference> = []

    mutating func inspect(_ steps: [MacroStep], parallel: Bool) throws {
        for step in steps {
            try inspect(step, parallel: parallel)
        }
    }

    private mutating func inspect(_ step: MacroStep, parallel: Bool) throws {
        switch step {
        case let .identified(_, enabled, body):
            if enabled {
                try inspect(body, parallel: parallel)
            }
        case let .conditional(_, success, fallback), let .branch(_, success, fallback):
            try inspect(success + fallback, parallel: parallel)
        case let .repeatSteps(_, body), let .repeatWhile(_, _, body):
            try inspect(body, parallel: parallel)
        case let .parallelGroup(body):
            guard !parallel else { throw MacroRuntimeError.invalidParallelAction }
            try inspect(body, parallel: true)
        default: try inspectLeaf(step, parallel: parallel)
        }
    }

    private mutating func inspectLeaf(_ step: MacroStep, parallel: Bool) throws {
        switch step {
        case let .executeAction(binding):
            guard !parallel else { throw MacroRuntimeError.invalidParallelAction }
            try record(binding)
        case let .runMacro(id):
            guard !parallel else { throw MacroRuntimeError.invalidParallelAction }
            references.insert(id)
        case .notify, .stop:
            guard !parallel else { throw MacroRuntimeError.invalidParallelAction }
        default: break
        }
    }

    private mutating func record(_ binding: ActionBinding) throws {
        guard binding.isEnabled, binding.trigger == .press, let allowed = classify(binding) else {
            throw MacroRuntimeError.invalidAction
        }
        if let old = actions[binding.id], old != allowed {
            throw MacroRuntimeError.invalidAction
        }
        actions[binding.id] = allowed
        if let integration = IntegrationID(binding: binding) {
            integrations.insert(integration)
        }
        if let plugin = PluginActionReference(binding: binding) {
            plugins.insert(plugin)
        }
    }
}

struct MacroVariables: Sendable {
    private(set) var values: [String: ConfigurationValue]
    var previous: Bool?

    func resolve(_ value: MacroOperand) throws -> ConfigurationValue {
        switch value {
        case let .value(value): return value
        case let .variable(name):
            guard let value = values[name] else { throw MacroRuntimeError.invalidVariable }
            return value
        }
    }

    mutating func set(_ name: String, to value: ConfigurationValue) throws {
        if let existing = values[name], existing.kind != value.kind {
            throw MacroRuntimeError.invalidVariable
        }
        values[name] = value
        guard values.count <= 33 else { throw MacroRuntimeError.invalidVariable }
    }

    mutating func restoreLoopIndex(_ previous: ConfigurationValue?) {
        values["loopIndex"] = previous
    }
}

private extension ConfigurationValue {
    var kind: ConfigurationKind {
        switch self {
        case .boolean: .boolean
        case .integer: .integer
        case .string: .string
        }
    }
}

extension MacroExpression {
    func evaluate(in variables: MacroVariables, connected: Bool) throws -> Bool {
        switch self {
        case let .literal(value): return value
        case .connected: return connected
        case .previousStepSucceeded:
            guard let previous = variables.previous else { throw MacroRuntimeError.invalidVariable }
            return previous
        case let .exists(name): return variables.values[name] != nil
        case let .isEmpty(value):
            guard case let .string(text) = try variables.resolve(value) else { throw MacroRuntimeError.invalidVariable }
            return text.isEmpty
        case let .compare(left, operation, right):
            return try operation.evaluate(variables.resolve(left), variables.resolve(right))
        default: return try booleanOperator(in: variables, connected: connected)
        }
    }

    private func booleanOperator(in variables: MacroVariables, connected: Bool) throws -> Bool {
        switch self {
        case let .and(left, right):
            try left.evaluate(in: variables, connected: connected)
                && right.evaluate(in: variables, connected: connected)
        case let .either(left, right):
            try left.evaluate(in: variables, connected: connected)
                || right.evaluate(in: variables, connected: connected)
        case let .not(expression): try !expression.evaluate(in: variables, connected: connected)
        default: throw MacroRuntimeError.invalidVariable
        }
    }
}

private extension MacroComparison {
    func evaluate(_ left: ConfigurationValue, _ right: ConfigurationValue) throws -> Bool {
        guard left.kind == right.kind else { throw MacroRuntimeError.invalidVariable }
        switch self {
        case .equals: return left == right
        case .notEquals: return left != right
        case .contains:
            guard case let .string(text) = left, case let .string(fragment) = right else {
                throw MacroRuntimeError.invalidVariable
            }
            return text.contains(fragment)
        default:
            guard case let .integer(lhs) = left, case let .integer(rhs) = right else {
                throw MacroRuntimeError.invalidVariable
            }
            return try ordered(lhs, rhs)
        }
    }

    private func ordered(_ lhs: Int64, _ rhs: Int64) throws -> Bool {
        switch self {
        case .greaterThan: lhs > rhs
        case .greaterThanOrEqual: lhs >= rhs
        case .lessThan: lhs < rhs
        case .lessThanOrEqual: lhs <= rhs
        default: throw MacroRuntimeError.invalidVariable
        }
    }
}
