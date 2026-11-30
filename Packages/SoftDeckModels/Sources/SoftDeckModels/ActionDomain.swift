import Foundation

public struct ActionTypeID: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String

    public init?(rawValue: String) {
        let segments = rawValue.split(separator: ".", omittingEmptySubsequences: false)
        let letters = "abcdefghijklmnopqrstuvwxyz"
        let allowed = letters + "0123456789-"
        guard rawValue.utf8.count <= 120, segments.count >= 3,
              segments.allSatisfy({ $0.first.map(letters.contains) == true && $0.allSatisfy(allowed.contains) })
        else { return nil }
        self.rawValue = rawValue
    }
}

public enum ActionCategory: String, Codable, Sendable {
    case application, keyboard, system, media, navigation, http, macro, plugin
    case artificialIntelligence = "ai"
}

public enum ActionPermission: String, Codable, Hashable, Sendable {
    case launchApplication
    case controlKeyboard
    case controlSystem
    case controlMedia
    case sendHTTPRequest
    case executeMacro
    case useAI
    case invokePlugin
}

public struct ActionDefinition: Equatable, Sendable {
    public let typeID: ActionTypeID
    public let displayName: String
    public let description: String
    public let category: ActionCategory
    public let configurationSchema: ActionConfigurationSchema
    public let supportedPlatforms: Set<DevicePlatform>
    public let requiredCapabilities: DeviceCapabilities
    public let requiredPermissions: Set<ActionPermission>
    public let schemaVersion: UInt16

    public init(
        typeID: ActionTypeID, displayName: String, description: String, category: ActionCategory,
        configurationSchema: ActionConfigurationSchema, supportedPlatforms: Set<DevicePlatform>,
        requiredCapabilities: DeviceCapabilities, requiredPermissions: Set<ActionPermission>, schemaVersion: UInt16
    ) throws {
        guard !supportedPlatforms.isEmpty, schemaVersion > 0, description.utf8.count <= 2048 else {
            throw DomainError.invalidConfiguration
        }
        self.typeID = typeID
        self.displayName = try DomainValidation.name(displayName)
        self.description = description
        self.category = category
        self.configurationSchema = configurationSchema
        self.supportedPlatforms = supportedPlatforms
        self.requiredCapabilities = requiredCapabilities
        self.requiredPermissions = requiredPermissions
        self.schemaVersion = schemaVersion
    }
}

public enum ActionTrigger: String, Codable, Sendable {
    case press, release, longPress
}

public struct ActionBinding: Codable, Identifiable, Equatable, Sendable {
    public let id: ActionBindingID
    public let typeID: ActionTypeID
    public let trigger: ActionTrigger
    public let configuration: ActionConfiguration
    public let executionOrder: Int
    public let isEnabled: Bool

    public init(
        id: ActionBindingID, typeID: ActionTypeID, trigger: ActionTrigger,
        configuration: ActionConfiguration, executionOrder: Int, isEnabled: Bool
    ) throws {
        guard (0 ... 1023).contains(executionOrder) else { throw DomainError.invalidBindings }
        self.id = id
        self.typeID = typeID
        self.trigger = trigger
        self.configuration = configuration
        self.executionOrder = executionOrder
        self.isEnabled = isEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case id, typeID, trigger, configuration, executionOrder, isEnabled
    }

    public init(from decoder: any Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: data.decode(ActionBindingID.self, forKey: .id),
                      typeID: data.decode(ActionTypeID.self, forKey: .typeID),
                      trigger: data.decode(ActionTrigger.self, forKey: .trigger),
                      configuration: data.decode(ActionConfiguration.self, forKey: .configuration),
                      executionOrder: data.decode(Int.self, forKey: .executionOrder),
                      isEnabled: data.decode(Bool.self, forKey: .isEnabled))
    }
}

public enum ActionExecutionStatus: String, Codable, Sendable {
    case queued, running, succeeded, failed, cancelled
}

public struct ExecutionFailure: Codable, Equatable, Sendable {
    public enum Code: String, Codable, Sendable {
        case handlerFailed = "action.handler_failed"
        case timedOut = "action.timed_out"
        case unsupported = "action.unsupported"
        case invalidConfiguration = "action.invalid_configuration"
        case cancelled = "action.cancelled"
    }

    public let code: Code
    public let isRetryable: Bool

    public init(code: Code, isRetryable: Bool = false) {
        self.code = code
        self.isRetryable = isRetryable
    }
}

public struct ExecutionResult: Equatable, Sendable {
    public let id: ExecutionID
    public let status: ActionExecutionStatus
    public let startedAt: Date
    public let finishedAt: Date?
    public let failure: ExecutionFailure?
    public let output: ActionConfiguration?

    public init(
        id: ExecutionID, status: ActionExecutionStatus, startedAt: Date, finishedAt: Date? = nil,
        failure: ExecutionFailure? = nil, output: ActionConfiguration? = nil
    ) throws {
        try DomainValidation.timestamps(from: startedAt, through: finishedAt ?? startedAt)
        switch status {
        case .queued, .running:
            guard finishedAt == nil, failure == nil, output == nil else { throw DomainError.invalidExecution }
        case .succeeded:
            guard finishedAt != nil, failure == nil else { throw DomainError.invalidExecution }
        case .failed:
            guard finishedAt != nil, failure != nil, output == nil else { throw DomainError.invalidExecution }
        case .cancelled:
            guard finishedAt != nil, failure == nil, output == nil else { throw DomainError.invalidExecution }
        }
        self.id = id
        self.status = status
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.failure = failure
        self.output = output
    }
}
