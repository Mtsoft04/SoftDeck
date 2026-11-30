import Foundation

public enum MacroStepTag: Sendable {}
public typealias MacroStepID = Identifier<MacroStepTag>

public struct MacroMetadata: Codable, Equatable, Sendable {
    public var description = ""
    public var symbol: String?
    public var accent: UInt32?
    public var enabled = true
    public var favorite = false
    public var order = 0
    public var revision = 0
    public var createdAt = Date()
    public var updatedAt = Date()

    public init() {
        let time = Date()
        createdAt = time
        updatedAt = time
    }

    var isValid: Bool {
        description.utf8.count <= 2048 && (symbol.map { IconReference(rawValue: $0) != nil } ?? true)
            && (accent.map { $0 <= 0xFFFFFF } ?? true) && revision >= 0 && order >= 0
            && (try? DomainValidation.timestamps(from: createdAt, through: updatedAt)) != nil
    }
}

public enum MacroOperand: Codable, Equatable, Sendable {
    case value(ConfigurationValue)
    case variable(String)

    func validate() throws {
        switch self {
        case let .value(value): _ = try ActionConfiguration(["value": value])
        case let .variable(name): _ = try ActionConfiguration([name: .boolean(true)])
        }
    }
}

public enum MacroComparison: String, Codable, CaseIterable, Equatable, Sendable {
    case equals, notEquals, greaterThan, greaterThanOrEqual, lessThan, lessThanOrEqual, contains
}

public indirect enum MacroExpression: Codable, Equatable, Sendable {
    case literal(Bool)
    case connected
    case previousStepSucceeded
    case compare(MacroOperand, MacroComparison, MacroOperand)
    case exists(String)
    case isEmpty(MacroOperand)
    case and(MacroExpression, MacroExpression)
    case either(MacroExpression, MacroExpression)
    case not(MacroExpression)

    public func validate() throws {
        var remaining = 32
        try validate(at: 1, remaining: &remaining)
    }

    private func validate(at depth: Int, remaining: inout Int) throws {
        guard depth <= 8, remaining > 0 else { throw DomainError.invalidMacro }
        remaining -= 1
        switch self {
        case .literal, .connected, .previousStepSucceeded: break
        case let .compare(left, _, right):
            try left.validate()
            try right.validate()
        case let .exists(name): try MacroOperand.variable(name).validate()
        case let .isEmpty(value): try value.validate()
        case let .and(left, right), let .either(left, right):
            try left.validate(at: depth + 1, remaining: &remaining)
            try right.validate(at: depth + 1, remaining: &remaining)
        case let .not(expression):
            try expression.validate(at: depth + 1, remaining: &remaining)
        }
    }
}

public enum MacroRunStatus: String, Codable, Equatable, Sendable {
    case queued, running, waiting, cancelling, succeeded, partialSuccess, failed
    case cancelled, timedOut, interrupted, unknownOutcome

    public var isTerminal: Bool {
        switch self {
        case .queued, .running, .waiting, .cancelling: false
        default: true
        }
    }
}

public struct MacroRunRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: ExecutionID
    public let macroID: MacroID
    public let revision: Int
    public let startedAt: Date
    public var finishedAt: Date?
    public var status: MacroRunStatus
    public var completed = 0
    public var failed = 0
    public var skipped = 0
    public var sequence = 0

    public init(
        id: ExecutionID = ExecutionID(), macroID: MacroID, revision: Int,
        startedAt: Date = Date(), status: MacroRunStatus = .queued
    ) {
        self.id = id
        self.macroID = macroID
        self.revision = revision
        self.startedAt = startedAt
        self.status = status
    }
}

public extension MacroID {
    init?(binding: ActionBinding) {
        let values = binding.configuration.values
        guard binding.typeID.rawValue == "softdeck.macro.execute", binding.isEnabled, binding.trigger == .press,
              values.count == 1, case let .string(value) = values["target"], let uuid = UUID(uuidString: value)
        else { return nil }
        self.init(uuid)
    }

    func executionBinding(order: Int) throws -> ActionBinding {
        guard let type = ActionTypeID(rawValue: "softdeck.macro.execute") else { throw DomainError.invalidBindings }
        let configuration = try ActionConfiguration(["target": .string(rawValue.uuidString)])
        return try ActionBinding(id: ActionBindingID(), typeID: type, trigger: .press,
                                 configuration: configuration, executionOrder: order, isEnabled: true)
    }
}
