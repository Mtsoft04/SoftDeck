import Foundation

public struct Identifier<Tag: Sendable>: Codable, Hashable, Sendable {
    public let rawValue: UUID

    public init(_ rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public enum DeviceTag: Sendable {}
public enum ActionTag: Sendable {}
public enum ProfileTag: Sendable {}
public enum DeckTag: Sendable {}
public enum ButtonTag: Sendable {}

public typealias DeviceID = Identifier<DeviceTag>
public typealias ActionID = Identifier<ActionTag>
public typealias ProfileID = Identifier<ProfileTag>
public typealias DeckID = Identifier<DeckTag>
public typealias ButtonID = Identifier<ButtonTag>

public enum ActionBindingTag: Sendable {}
public enum MacroTag: Sendable {}
public enum SessionTag: Sendable {}
public enum MessageTag: Sendable {}
public enum RequestTag: Sendable {}
public enum EventTag: Sendable {}
public enum ExecutionTag: Sendable {}
public enum PluginTag: Sendable {}

public typealias ActionBindingID = Identifier<ActionBindingTag>
public typealias MacroID = Identifier<MacroTag>
public typealias SessionID = Identifier<SessionTag>
public typealias MessageID = Identifier<MessageTag>
public typealias RequestID = Identifier<RequestTag>
public typealias EventID = Identifier<EventTag>
public typealias ExecutionID = Identifier<ExecutionTag>
public typealias PluginID = Identifier<PluginTag>
