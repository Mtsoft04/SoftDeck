import Foundation

public enum DeviceCapability: String, Codable, Hashable, Sendable {
    case applications
    case keyboard
    case system
    case media
    case navigation
    case http
    case macros
    case artificialIntelligence = "ai"
    case plugins
}

public struct DeviceCapabilities: Equatable, Sendable {
    public let values: Set<DeviceCapability>

    public init(_ values: Set<DeviceCapability> = []) {
        self.values = values
    }
}

public struct Device: Identifiable, Equatable, Sendable {
    public let id: DeviceID
    public let displayName: String
    public let platform: DevicePlatform
    public let operatingSystemVersion: SemanticVersion
    public let applicationVersion: SemanticVersion
    public let capabilities: DeviceCapabilities
    public let lastSeenAt: Date

    public init(
        id: DeviceID, displayName: String, platform: DevicePlatform, operatingSystemVersion: SemanticVersion,
        applicationVersion: SemanticVersion, capabilities: DeviceCapabilities, lastSeenAt: Date
    ) throws {
        try DomainValidation.timestamps(from: lastSeenAt, through: lastSeenAt)
        self.id = id
        self.displayName = try DomainValidation.name(displayName)
        self.platform = platform
        self.operatingSystemVersion = operatingSystemVersion
        self.applicationVersion = applicationVersion
        self.capabilities = capabilities
        self.lastSeenAt = lastSeenAt
    }
}
