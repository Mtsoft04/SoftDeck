public enum DevicePlatform: String, Codable, Sendable {
    case iOS = "ios"
    case android
    case macOS = "macos"
    case windows
}

public struct DeviceInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: DeviceID
    public let name: String
    public let platform: DevicePlatform

    public init(id: DeviceID, name: String, platform: DevicePlatform) {
        self.id = id
        self.name = name
        self.platform = platform
    }
}

public enum ConnectionStatus: String, Codable, Sendable {
    case disconnected
    case connecting
    case connected

    public var displayName: String {
        switch self {
        case .disconnected: "Disconnected"
        case .connecting: "Connecting"
        case .connected: "Connected"
        }
    }
}

public enum AgentStatus: String, Codable, Sendable {
    case stopped
    case running

    public var displayName: String {
        switch self {
        case .stopped: "Stopped"
        case .running: "Running"
        }
    }
}
