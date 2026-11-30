import Foundation
import SoftDeckModels

public enum MacroInterchange {
    public static let byteLimit = 512 * 1024

    public static func export(
        _ definition: MacroDefinition, allows: @escaping (ActionBinding) -> Bool
    ) throws -> Data {
        let portable = try copy(definition, id: definition.id, remap: false, portable: true, allows: allows)
        let data = try JSONEncoder().encode(portable)
        guard data.count <= byteLimit else { throw DomainError.invalidMacro }
        return data
    }

    public static func preview(_ data: Data, allows: @escaping (ActionBinding) -> Bool) throws -> MacroDefinition {
        guard data.count <= byteLimit else { throw DomainError.invalidMacro }
        let macro = try JSONDecoder().decode(MacroDefinition.self, from: data)
        return try copy(macro, id: MacroID(), remap: true, portable: true, allows: allows)
    }

    public static func duplicate(_ definition: MacroDefinition, name: String) throws -> MacroDefinition {
        try copy(definition, id: MacroID(), name: name, remap: true, portable: false, allows: { _ in true })
    }

    private static func copy(
        _ definition: MacroDefinition, id: MacroID, name: String? = nil, remap: Bool,
        portable: Bool, allows: @escaping (ActionBinding) -> Bool
    ) throws -> MacroDefinition {
        if portable, !definition.referencedMacros.isEmpty {
            throw DomainError.missingMacro
        }
        var metadata = definition.metadata
        metadata.favorite = false
        metadata.revision = 0
        if portable {
            metadata.enabled = false
        }
        if remap {
            metadata.createdAt = Date()
            metadata.updatedAt = metadata.createdAt
        }
        let transform = MacroStepCopy(remap: remap, portable: portable, allows: allows)
        return try MacroDefinition(
            id: id, name: name ?? definition.name, steps: definition.steps.map(transform.step),
            executionPolicy: definition.executionPolicy, failurePolicy: definition.failurePolicy,
            metadata: metadata, variables: ActionConfiguration(definition.variables.values.mapValues(transform.value))
        )
    }
}

private struct MacroStepCopy {
    let remap: Bool
    let portable: Bool
    let allows: (ActionBinding) -> Bool

    func step(_ step: MacroStep) throws -> MacroStep {
        switch step {
        case let .identified(id, enabled, body):
            return try .identified(id: remap ? MacroStepID() : id, enabled: enabled, step: self.step(body))
        case let .executeAction(action):
            guard allows(action) else { throw MacroRuntimeError.invalidAction }
            guard remap else { return step }
            return try .executeAction(ActionBinding(
                id: ActionBindingID(), typeID: action.typeID, trigger: action.trigger,
                configuration: action.configuration, executionOrder: action.executionOrder, isEnabled: action.isEnabled
            ))
        case let .waitUntil(expression, time, interval):
            return .waitUntil(sanitized(expression), milliseconds: time, pollingMilliseconds: interval)
        case let .setVariable(name, item): return .setVariable(name: name, value: value(item))
        case .notify where portable: return .notify("Macro checkpoint")
        default: return try nestedStep(step)
        }
    }

    private func nestedStep(_ step: MacroStep) throws -> MacroStep {
        switch step {
        case let .conditional(condition, yes, negative):
            let safe = try MacroCondition(key: condition.key, equals: value(condition.equals))
            return try .conditional(condition: safe, then: yes.map(self.step), otherwise: negative.map(self.step))
        case let .branch(expression, yes, negative):
            return try .branch(sanitized(expression), then: yes.map(self.step), otherwise: negative.map(self.step))
        case let .repeatSteps(count, children): return try .repeatSteps(count: count, steps: children.map(self.step))
        case let .repeatWhile(condition, limit, children):
            return try .repeatWhile(sanitized(condition), limit: limit, steps: children.map(self.step))
        case let .parallelGroup(children): return try .parallelGroup(children.map(self.step))
        default: return step
        }
    }

    func value(_ value: ConfigurationValue) -> ConfigurationValue {
        if portable, case .string = value {
            return .string("")
        }
        return value
    }

    private func operand(_ operand: MacroOperand) -> MacroOperand {
        if case let .value(raw) = operand {
            return .value(value(raw))
        }
        return operand
    }

    private func sanitized(_ expression: MacroExpression) -> MacroExpression {
        switch expression {
        case let .compare(left, operation, right): .compare(operand(left), operation, operand(right))
        case let .isEmpty(item): .isEmpty(operand(item))
        case let .and(left, right): .and(sanitized(left), sanitized(right))
        case let .either(left, right): .either(sanitized(left), sanitized(right))
        case let .not(child): .not(sanitized(child))
        default: expression
        }
    }
}
