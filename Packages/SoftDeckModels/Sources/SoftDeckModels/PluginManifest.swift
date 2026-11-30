import Foundation

public struct PluginKey: Hashable, Codable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) throws {
        let parts = rawValue.split(separator: ".", omittingEmptySubsequences: false)
        guard (3 ... 5).contains(parts.count), rawValue.utf8.count <= 75,
              parts.allSatisfy({ Self.validSlug(String($0)) }) else { throw PluginFailure.invalidManifest }
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        try self.init(decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(rawValue)
    }

    static func validSlug(_ value: String) -> Bool {
        guard let first = value.utf8.first, (97 ... 122).contains(first), value.utf8.count <= 24 else {
            return false
        }
        return value.utf8.allSatisfy { (97 ... 122).contains($0) || (48 ... 57).contains($0) || $0 == 45 }
    }

    public var isReserved: Bool {
        rawValue.hasPrefix("com.softdeck.") || rawValue.hasPrefix("com.softmanh.")
    }
}

public struct PluginVersion: Comparable, Codable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(_ value: String) throws {
        guard let parsed = try? SemanticVersion(value), parsed.prerelease == nil, parsed.buildMetadata == nil else {
            throw PluginFailure.invalidManifest
        }
        (major, minor, patch) = (Int(parsed.major), Int(parsed.minor), Int(parsed.patch))
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }

    public init(from decoder: any Decoder) throws {
        try self.init(decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

public enum PluginFailure: String, Error, Codable, Equatable, Sendable {
    case invalidManifest, invalidPackage, oversized, incompatible, invalidSignature
    case untrustedPublisher, revokedPublisher, unsignedDisabled, identityConflict
    case missingDependency, dependencyCycle, permissionDenied, missingConfiguration
    case unavailable, busy, timedOut, cancelled, versionRejected, actionFailed
}

public enum PluginPermission: String, Codable, CaseIterable, Sendable {
    case display, readStorage, writeStorage, http, audio
    case artificialIntelligence = "ai"
}

public enum PluginOperation: String, Codable, CaseIterable, Sendable {
    case showMessage, readCounter, incrementCounter, reviewHTTP, reviewAI, volumeDown

    public var permission: PluginPermission {
        switch self {
        case .showMessage: .display
        case .readCounter: .readStorage
        case .incrementCounter: .writeStorage
        case .reviewHTTP: .http
        case .reviewAI: .artificialIntelligence
        case .volumeDown: .audio
        }
    }

    public var allowedInMacro: Bool {
        self == .showMessage || self == .readCounter || self == .incrementCounter
    }

    public var hasIntegration: Bool {
        self == .reviewHTTP || self == .reviewAI
    }
}

public struct PluginActionDefinition: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let operation: PluginOperation
    public let message: String?

    public init(id: String, name: String, operation: PluginOperation, message: String? = nil) {
        self.id = id
        self.name = name
        self.operation = operation
        self.message = message
    }
}

public struct PluginDependency: Codable, Equatable, Sendable {
    public let id: PluginKey
    public let minimumVersion: PluginVersion

    public init(id: PluginKey, minimumVersion: PluginVersion) {
        self.id = id
        self.minimumVersion = minimumVersion
    }
}

public struct PluginManifest: Identifiable, Codable, Equatable, Sendable {
    public let schema: Int
    public let id: PluginKey
    public let version: PluginVersion
    public let name: String
    public let summary: String
    public let publisher: String
    public let category: PluginCategory
    public let minimumHost: PluginVersion
    public let platforms: [DevicePlatform]
    public let permissions: [PluginPermission]
    public let dependencies: [PluginDependency]
    public let actions: [PluginActionDefinition]

    public init(
        id: PluginKey, version: PluginVersion, name: String, summary: String,
        publisher: String, category: PluginCategory, minimumHost: PluginVersion,
        platforms: [DevicePlatform], permissions: [PluginPermission], dependencies: [PluginDependency] = [],
        actions: [PluginActionDefinition]
    ) {
        schema = 1
        self.id = id
        self.version = version
        self.name = name
        self.summary = summary
        self.publisher = publisher
        self.category = category
        self.minimumHost = minimumHost
        self.platforms = platforms
        self.permissions = permissions
        self.dependencies = dependencies
        self.actions = actions
    }

    public func validate() throws {
        guard schema == 1, Self.validText(name, 96), Self.validText(summary, 512),
              Self.validText(publisher, 96), (1 ... 16).contains(actions.count),
              (1 ... 2).contains(platforms.count), Set(platforms).count == platforms.count,
              platforms.allSatisfy({ $0 == .iOS || $0 == .macOS }), dependencies.count <= 8,
              Set(dependencies.map(\.id)).count == dependencies.count, !dependencies.contains(where: { $0.id == id })
        else { throw PluginFailure.invalidManifest }

        let required = Set(actions.map(\.operation.permission))
        guard permissions.count == required.count, Set(permissions) == required,
              Set(actions.map(\.id)).count == actions.count, actions.allSatisfy(Self.validAction)
        else { throw PluginFailure.invalidManifest }
    }

    private static func validAction(_ action: PluginActionDefinition) -> Bool {
        guard PluginKey.validSlug(action.id), validText(action.name, 96) else { return false }
        if action.operation == .showMessage {
            return action.message.map { validText($0, 512) } ?? false
        }
        return action.message == nil
    }

    static func validText(_ value: String, _ limit: Int) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.utf8.count <= limit
            && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
}

public enum PluginCategory: String, Codable, CaseIterable, Sendable {
    case productivity, integrations, media, utilities
}

public struct PluginActionReference: Hashable, Identifiable, Sendable {
    public let plugin: PluginKey
    public let action: String
    public var id: String {
        "plugin.\(plugin.rawValue).\(action)"
    }

    public init(plugin: PluginKey, action: String) {
        self.plugin = plugin
        self.action = action
    }

    public init?(binding: ActionBinding) {
        let parts = binding.typeID.rawValue.split(separator: ".")
        guard parts.first == "plugin", let action = parts.last, parts.count >= 5,
              binding.isEnabled, binding.trigger == .press,
              binding.configuration.values.keys.allSatisfy({ $0 == "output" }),
              binding.configuration.values["output"] == nil || Self.outputVariable(for: binding) != nil,
              let plugin = try? PluginKey(parts.dropFirst().dropLast().joined(separator: ".")),
              PluginKey.validSlug(String(action)) else { return nil }
        self.init(plugin: plugin, action: String(action))
    }

    public static func outputVariable(for binding: ActionBinding) -> String? {
        guard case let .string(name)? = binding.configuration.values["output"],
              name != "loopIndex", ActionConfiguration.isValidKey(name) else { return nil }
        return name
    }

    public func binding(order: Int, output: String? = nil) throws -> ActionBinding {
        guard PluginKey.validSlug(action), output != "loopIndex", let type = ActionTypeID(rawValue: id) else {
            throw PluginFailure.invalidManifest
        }
        let configuration = try ActionConfiguration(output.map { ["output": .string($0)] } ?? [:])
        return try ActionBinding(id: ActionBindingID(), typeID: type, trigger: .press, configuration: configuration,
                                 executionOrder: order, isEnabled: true)
    }
}
