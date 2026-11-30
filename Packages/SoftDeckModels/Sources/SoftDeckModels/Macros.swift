public struct MacroCondition: Codable, Equatable, Sendable {
    public let key: String
    public let equals: ConfigurationValue

    public init(key: String, equals: ConfigurationValue) throws {
        _ = try ActionConfiguration([key: equals])
        self.key = key
        self.equals = equals
    }
}

public indirect enum MacroStep: Codable, Equatable, Sendable {
    case executeAction(ActionBinding)
    case delay(Duration)
    case conditional(condition: MacroCondition, then: [MacroStep], otherwise: [MacroStep])
    case repeatSteps(count: Int, steps: [MacroStep])
    case parallelGroup([MacroStep])
    case runMacro(MacroID)
    case identified(id: MacroStepID, enabled: Bool, step: MacroStep)
    case setVariable(name: String, value: ConfigurationValue)
    case branch(MacroExpression, then: [MacroStep], otherwise: [MacroStep])
    case repeatWhile(MacroExpression, limit: Int, steps: [MacroStep])
    case waitUntil(MacroExpression, milliseconds: Int, pollingMilliseconds: Int)
    case notify(String)
    case stop
}

public enum MacroFailurePolicy: String, Codable, Sendable {
    case stopOnFailure, continueOnFailure
}

public struct MacroDefinition: Codable, Identifiable, Equatable, Sendable {
    public static let maximumDepth = 8
    public static let maximumStepCount = 256
    public static let maximumDefinitions = 200
    public static let maximumCallDepth = 5
    public static let maximumParallelBranches = 4
    public static let maximumDelay = Duration.seconds(60)
    public static let maximumLoopIterations = 100
    public static let maximumDefinedSteps = 100

    public let id: MacroID
    public let name: String
    public let steps: [MacroStep]
    public let executionPolicy: ExecutionPolicy
    public let failurePolicy: MacroFailurePolicy
    public let referenceOccurrences: [MacroID: Int]
    public let expandedLocalStepCount: Int
    public let metadata: MacroMetadata
    public let variables: ActionConfiguration
    public var referencedMacros: Set<MacroID> {
        Set(referenceOccurrences.keys)
    }

    public init(
        id: MacroID, name: String, steps: [MacroStep], executionPolicy: ExecutionPolicy,
        failurePolicy: MacroFailurePolicy, metadata: MacroMetadata = .init(),
        variables: ActionConfiguration = .init()
    ) throws {
        var validation = MacroValidation(timeout: executionPolicy.timeout.limit)
        guard !steps.isEmpty, (executionPolicy.retry?.maximumRetries ?? 0) <= 3,
              variables.values["loopIndex"] == nil, metadata.isValid else { throw DomainError.invalidMacro }
        try validation.validate(steps, at: 1, multiplier: 1)
        guard validation.references[id] == nil else { throw DomainError.recursiveMacro }
        self.id = id
        self.name = try DomainValidation.name(name)
        self.steps = steps
        self.executionPolicy = executionPolicy
        self.failurePolicy = failurePolicy
        self.metadata = metadata
        self.variables = variables
        referenceOccurrences = validation.references
        expandedLocalStepCount = validation.count
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, name, steps, timeout, retry, failurePolicy, metadata, variables
    }

    public init(from decoder: any Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        guard try data.decode(Int.self, forKey: .schemaVersion) == 1 else { throw DomainError.invalidVersion }
        let timeout = try TimeoutConfiguration(limit: data.decode(Duration.self, forKey: .timeout))
        let retry = try data.decodeIfPresent(RetryPolicy.self, forKey: .retry)
        try self.init(id: data.decode(MacroID.self, forKey: .id), name: data.decode(String.self, forKey: .name),
                      steps: data.decode([MacroStep].self, forKey: .steps),
                      executionPolicy: ExecutionPolicy(timeout: timeout, retry: retry),
                      failurePolicy: data.decode(MacroFailurePolicy.self, forKey: .failurePolicy),
                      metadata: data.decodeIfPresent(MacroMetadata.self, forKey: .metadata) ?? .init(),
                      variables: data.decodeIfPresent(ActionConfiguration.self, forKey: .variables) ?? .init())
    }

    public func encode(to encoder: any Encoder) throws {
        var data = encoder.container(keyedBy: CodingKeys.self)
        try data.encode(1, forKey: .schemaVersion)
        try data.encode(id, forKey: .id)
        try data.encode(name, forKey: .name)
        try data.encode(steps, forKey: .steps)
        try data.encode(executionPolicy.timeout.limit, forKey: .timeout)
        try data.encodeIfPresent(executionPolicy.retry, forKey: .retry)
        try data.encode(failurePolicy, forKey: .failurePolicy)
        try data.encode(metadata, forKey: .metadata)
        try data.encode(variables, forKey: .variables)
    }
}

private struct MacroValidation {
    let timeout: Duration
    var count = 0
    var definitions = 0
    var identifiers: Set<MacroStepID> = []
    var references: [MacroID: Int] = [:]

    mutating func validate(_ steps: [MacroStep], at depth: Int, multiplier: Int) throws {
        guard depth <= MacroDefinition.maximumDepth else { throw DomainError.invalidMacro }
        for step in steps {
            definitions += 1
            guard definitions <= MacroDefinition.maximumDefinedSteps else { throw DomainError.invalidMacro }
            if case let .identified(id, _, body) = step {
                guard identifiers.insert(id).inserted else { throw DomainError.invalidMacro }
                if case .identified = body {
                    throw DomainError.invalidMacro
                }
                try validateNode(body, at: depth, multiplier: multiplier)
            } else {
                try validateNode(step, at: depth, multiplier: multiplier)
            }
        }
    }

    private mutating func validateNode(_ step: MacroStep, at depth: Int, multiplier: Int) throws {
        count += multiplier
        guard count <= MacroDefinition.maximumStepCount else { throw DomainError.invalidMacro }
        try validateStep(step, at: depth, multiplier: multiplier)
    }

    private mutating func validateStep(_ step: MacroStep, at depth: Int, multiplier: Int) throws {
        switch step {
        case let .branch(condition, success, fallback):
            try condition.validate()
            try validateBranch(success + fallback, depth: depth, multiplier: multiplier)
        case let .conditional(condition, success, fallback):
            _ = try ActionConfiguration([condition.key: condition.equals])
            try validateBranch(success + fallback, depth: depth, multiplier: multiplier)
        case let .repeatWhile(condition, limit, nested):
            try condition.validate()
            try validateLoop(limit, nested: nested, depth: depth, multiplier: multiplier)
        case let .repeatSteps(count, nested):
            try validateLoop(count, nested: nested, depth: depth, multiplier: multiplier)
        case let .parallelGroup(nested):
            let bounds = 2 ... MacroDefinition.maximumParallelBranches
            guard bounds.contains(nested.count) else { throw DomainError.invalidMacro }
            try validate(nested, at: depth + 1, multiplier: multiplier)
        case let .runMacro(id):
            references[id, default: 0] += multiplier
        default: try validateLeaf(step)
        }
    }

    private func validateLeaf(_ step: MacroStep) throws {
        switch step {
        case .executeAction, .stop: break
        case let .delay(duration):
            let limit = min(timeout, MacroDefinition.maximumDelay)
            guard duration > .zero, duration <= limit else { throw DomainError.invalidMacro }
        case let .notify(message):
            guard !message.isEmpty, message.utf8.count <= 240 else { throw DomainError.invalidMacro }
        case let .setVariable(name, value):
            _ = try ActionConfiguration([name: value])
            guard name != "loopIndex" else { throw DomainError.invalidMacro }
        case let .waitUntil(condition, milliseconds, polling):
            try condition.validate()
            let duration = Duration.milliseconds(milliseconds)
            guard duration > .zero, duration <= min(timeout, MacroDefinition.maximumDelay),
                  (100 ... 5000).contains(polling) else { throw DomainError.invalidMacro }
        default: throw DomainError.invalidMacro
        }
    }

    private mutating func validateBranch(_ steps: [MacroStep], depth: Int, multiplier: Int) throws {
        guard !steps.isEmpty else { throw DomainError.invalidMacro }
        try validate(steps, at: depth + 1, multiplier: multiplier)
    }

    private mutating func validateLoop(_ count: Int, nested: [MacroStep], depth: Int, multiplier: Int) throws {
        guard (1 ... MacroDefinition.maximumLoopIterations).contains(count), !nested.isEmpty else {
            throw DomainError.invalidMacro
        }
        try validate(nested, at: depth + 1, multiplier: multiplier * count)
    }
}

public protocol MacroExecutor: Sendable {
    /// Implementations must observe cancellation and enforce the definition's timeout.
    func execute(_ macro: MacroDefinition, executionID: ExecutionID) async throws -> ExecutionResult
}
