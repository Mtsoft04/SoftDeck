import Foundation

public enum ResourceTag: Sendable {}
public typealias ResourceID = Identifier<ResourceTag>

public enum ResourceKind: String, Codable, CaseIterable, Sendable {
    case application, file, folder, website
}

public enum ResourceLaunchMode: String, Codable, CaseIterable, Sendable {
    case open, reveal, activate
}

public struct ResourceBinding: Codable, Equatable, Sendable {
    public static var actionType: ActionTypeID { ActionTypeID(rawValue: "softdeck.resource.open")! }

    public let agentID: DeviceID
    public let resourceID: ResourceID
    public let mode: ResourceLaunchMode

    public init(agentID: DeviceID, resourceID: ResourceID, mode: ResourceLaunchMode) {
        self.agentID = agentID
        self.resourceID = resourceID
        self.mode = mode
    }

    public init?(_ binding: ActionBinding) {
        guard binding.typeID == Self.actionType else { return nil }
        self.init(configuration: binding.configuration)
    }

    public init?(configuration: ActionConfiguration) {
        let fields = configuration.values
        guard fields.count == 4, fields["schema"] == .integer(1),
              case let .string(agent)? = fields["agentID"], let agentID = UUID(uuidString: agent),
              case let .string(resource)? = fields["resourceID"], let resourceID = UUID(uuidString: resource),
              case let .string(mode)? = fields["mode"], let launchMode = ResourceLaunchMode(rawValue: mode)
        else { return nil }
        self.init(agentID: DeviceID(agentID), resourceID: ResourceID(resourceID), mode: launchMode)
    }

    private struct WireKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init?(intValue: Int) { return nil }
        init(stringValue: String) { self.stringValue = stringValue }
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: WireKey.self)
        guard Set(values.allKeys.map(\.stringValue)) == ["agentID", "resourceID", "mode"] else {
            throw DomainError.invalidBindings
        }
        self.init(agentID: try values.decode(DeviceID.self, forKey: WireKey(stringValue: "agentID")),
                  resourceID: try values.decode(ResourceID.self, forKey: WireKey(stringValue: "resourceID")),
                  mode: try values.decode(ResourceLaunchMode.self, forKey: WireKey(stringValue: "mode")))
    }

    public func action(order: Int = 0) throws -> ActionBinding {
        let config = try ActionConfiguration([
            "schema": .integer(1), "agentID": .string(agentID.rawValue.uuidString),
            "resourceID": .string(resourceID.rawValue.uuidString), "mode": .string(mode.rawValue),
        ])
        return try ActionBinding(id: .init(), typeID: Self.actionType, trigger: .press,
                                 configuration: config, executionOrder: order, isEnabled: true)
    }
}

public enum ResourceAvailability: String, Codable, Sendable {
    case available, running, notRunning, missing, changed, permissionRequired, unsupported, unknown
}

public struct ResourceSummary: Codable, Equatable, Identifiable, Sendable {
    public let id: ResourceID
    public let agentID: DeviceID
    public let name: String
    public let kind: ResourceKind
    public let modes: [ResourceLaunchMode]
    public let availability: ResourceAvailability

    public init(id: ResourceID, agentID: DeviceID, name: String, kind: ResourceKind,
                modes: [ResourceLaunchMode], availability: ResourceAvailability) {
        self.id = id
        self.agentID = agentID
        self.name = name
        self.kind = kind
        self.modes = modes
        self.availability = availability
    }
}
