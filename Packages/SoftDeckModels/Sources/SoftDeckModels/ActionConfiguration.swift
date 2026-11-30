public enum ConfigurationValue: Equatable, Sendable, Codable {
    case boolean(Bool)
    case integer(Int64)
    case string(String)

    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let boolean = try? value.decode(Bool.self) {
            self = .boolean(boolean)
        } else if let integer = try? value.decode(Int64.self) {
            self = .integer(integer)
        } else {
            self = try .string(value.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case let .boolean(boolean): try value.encode(boolean)
        case let .integer(integer): try value.encode(integer)
        case let .string(string): try value.encode(string)
        }
    }
}

public enum ConfigurationKind: String, Codable, Equatable, Sendable {
    case boolean
    case integer
    case string

    public func matches(_ value: ConfigurationValue) -> Bool {
        switch (self, value) {
        case (.boolean, .boolean), (.integer, .integer), (.string, .string): true
        default: false
        }
    }
}

public struct ActionConfiguration: Codable, Equatable, Sendable {
    public let values: [String: ConfigurationValue]

    public init() {
        values = [:]
    }

    public init(_ values: [String: ConfigurationValue]) throws {
        guard values.count <= 32, values.allSatisfy({ key, value in
            Self.isValidKey(key) && Self.isValidValue(value)
        }) else { throw DomainError.invalidConfiguration }
        self.values = values
    }

    public init(from decoder: any Decoder) throws {
        try self.init(decoder.singleValueContainer().decode([String: ConfigurationValue].self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(values)
    }

    static func isValidKey(_ key: String) -> Bool {
        let allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
        return (1 ... 64).contains(key.utf8.count) && key.allSatisfy(allowed.contains)
    }

    private static func isValidValue(_ value: ConfigurationValue) -> Bool {
        if case let .string(text) = value {
            return text.utf8.count <= 4096
        }
        return true
    }
}

public struct ConfigurationField: Equatable, Sendable {
    public let kind: ConfigurationKind
    public let isRequired: Bool

    public init(_ kind: ConfigurationKind, required: Bool = true) {
        self.kind = kind
        isRequired = required
    }
}

public struct ActionConfigurationSchema: Equatable, Sendable {
    public let fields: [String: ConfigurationField]

    public init() {
        fields = [:]
    }

    public init(fields: [String: ConfigurationField]) throws {
        guard fields.count <= 32, fields.keys.allSatisfy(ActionConfiguration.isValidKey) else {
            throw DomainError.invalidConfiguration
        }
        self.fields = fields
    }
}
