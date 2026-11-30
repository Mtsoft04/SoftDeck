import Foundation

public enum IntegrationTag: Sendable {}
public enum CredentialTag: Sendable {}
public enum IntegrationRunTag: Sendable {}
public enum IntegrationEnvironmentTag: Sendable {}

public typealias IntegrationID = Identifier<IntegrationTag>
public typealias CredentialID = Identifier<CredentialTag>
public typealias IntegrationExecutionID = Identifier<IntegrationRunTag>
public typealias EnvironmentID = Identifier<IntegrationEnvironmentTag>

public enum IntegrationKind: String, Codable, CaseIterable, Sendable {
    case rest, webhook, openAI, gemini, claude, compatible

    public var isAI: Bool {
        switch self {
        case .rest, .webhook: false
        default: true
        }
    }

    public var officialEndpoint: String? {
        switch self {
        case .openAI: "https://api.openai.com"
        case .gemini: "https://generativelanguage.googleapis.com"
        case .claude: "https://api.anthropic.com"
        default: nil
        }
    }
}

public enum IntegrationMethod: String, Codable, CaseIterable, Sendable {
    case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
    case head = "HEAD", options = "OPTIONS"
}

public enum IntegrationAuthentication: String, Codable, CaseIterable, Sendable {
    case none, bearer, apiKey, basic
}

public enum IntegrationFailure: String, Error, Codable, Equatable, Sendable {
    case invalidConfiguration, blockedEndpoint, blockedRedirect, invalidCredential
    case authorizationRequired, disabled, busy, budgetExceeded, responseTooLarge
    case unavailable, timeout, cancelled, rejected, invalidResponse, throttled, unknownOutcome
}

public struct IntegrationDefinition: Identifiable, Codable, Equatable, Sendable {
    public private(set) var id: IntegrationID
    public var version = 1
    public var revision = 0
    public var name = ""
    public var kind: IntegrationKind = .rest
    public var endpoint = ""
    public var method: IntegrationMethod = .get
    public var body = ""
    public var contentType: IntegrationContent = .json
    public var providerModel = ""
    public var instruction = ""
    public var tokenLimit = 512
    public var dailyLimit = 20
    public var monthlyLimit: Int?
    public var dailyOutputTokenBudget: Int?
    public var timeoutSeconds = 25
    public var enabled = true
    public var favorite = false
    public var authentication: IntegrationAuthentication = .none
    public var credential: CredentialID?
    public var collection = ""
    public var responsePath = ""

    public init(id: IntegrationID = IntegrationID()) {
        self.id = id
    }

    public func duplicated(name: String) -> Self {
        var copy = self
        copy.id = IntegrationID()
        copy.name = name
        copy.enabled = false
        copy.favorite = false
        copy.revision = 0
        copy.credential = nil
        return copy
    }

    public func validate() throws {
        guard version == 1, revision >= 0, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.utf8.count <= 96, endpoint.utf8.count <= 2048, body.utf8.count <= 32768,
              instruction.utf8.count <= 4096, (1 ... 4096).contains(tokenLimit),
              (1 ... 500).contains(dailyLimit), (5 ... 60).contains(timeoutSeconds),
              monthlyLimit.map({ (1 ... 1000).contains($0) }) ?? true,
              dailyOutputTokenBudget.map({ (1024 ... 500_000).contains($0) }) ?? true,
              collection.utf8.count <= 96, responsePath.utf8.count <= 256
        else { throw IntegrationFailure.invalidConfiguration }

        if kind.isAI {
            let model = providerModel
            guard !model.isEmpty, model.utf8.count <= 128,
                  model.utf8.allSatisfy(Self.modelCharacter), !model.contains(".."),
                  !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw IntegrationFailure.invalidConfiguration }
        } else {
            if [.get, .head].contains(method), !body.isEmpty {
                throw IntegrationFailure.invalidConfiguration
            }
            if kind == .webhook, method != .post {
                throw IntegrationFailure.invalidConfiguration
            }
        }
    }

    private static func modelCharacter(_ byte: UInt8) -> Bool {
        (48 ... 57).contains(byte) || (65 ... 90).contains(byte) || (97 ... 122).contains(byte)
            || [45, 46, 95].contains(byte)
    }
}

public enum IntegrationContent: String, Codable, CaseIterable, Sendable {
    case json = "application/json", plainText = "text/plain"
    case form = "application/x-www-form-urlencoded"
}

public struct IntegrationOutcome: Sendable {
    public let status: Int
    public let text: String
    public let inputTokens: Int?
    public let outputTokens: Int?
    public let value: ConfigurationValue?

    public init(
        status: Int, text: String, inputTokens: Int? = nil, outputTokens: Int? = nil, value: ConfigurationValue? = nil
    ) {
        self.status = status
        self.text = text
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.value = value
    }
}

public struct IntegrationRun: Identifiable, Codable, Equatable, Sendable {
    public let id: IntegrationExecutionID
    public let integration: IntegrationID
    public let date: Date
    public var failure: IntegrationFailure?
    public var status: Int?
    public var inputTokens: Int?
    public var outputTokens: Int?
    public var provider: IntegrationKind?
    public var reservedOutputTokens: Int?

    public init(integration: IntegrationID, date: Date) {
        id = IntegrationExecutionID()
        self.integration = integration
        self.date = date
    }
}

public extension IntegrationID {
    static var bindingType: String {
        "softdeck.integration.execute"
    }

    init?(binding: ActionBinding) {
        let settings = binding.configuration.values
        guard binding.typeID.rawValue == Self.bindingType, binding.trigger == .press, binding.isEnabled,
              settings.keys.allSatisfy({ $0 == "integration" || $0 == "output" }),
              case let .string(raw)? = settings["integration"], let id = UUID(uuidString: raw),
              settings["output"] == nil || Self.outputVariable(for: binding) != nil else { return nil }
        self.init(id)
    }

    static func outputVariable(for binding: ActionBinding) -> String? {
        guard case let .string(name)? = binding.configuration.values["output"],
              name != "loopIndex", ActionConfiguration.isValidKey(name) else { return nil }
        return name
    }

    func binding(order: Int) throws -> ActionBinding {
        try binding(order: order, output: nil)
    }

    func binding(order: Int, output: String?) throws -> ActionBinding {
        guard let type = ActionTypeID(rawValue: Self.bindingType), output != "loopIndex" else {
            throw IntegrationFailure.invalidConfiguration
        }
        var fields: [String: ConfigurationValue] = ["integration": .string(rawValue.uuidString)]
        if let output {
            fields["output"] = .string(output)
        }
        let settings = try ActionConfiguration(fields)
        return try ActionBinding(id: ActionBindingID(), typeID: type, trigger: .press, configuration: settings,
                                 executionOrder: order, isEnabled: true)
    }
}

public struct IntegrationEnvironment: Identifiable, Codable, Equatable, Sendable {
    public let id: EnvironmentID
    public var name: String
    public var origin: String

    public init(id: EnvironmentID = EnvironmentID(), name: String, origin: String) {
        self.id = id
        self.name = name
        self.origin = origin
    }
}
