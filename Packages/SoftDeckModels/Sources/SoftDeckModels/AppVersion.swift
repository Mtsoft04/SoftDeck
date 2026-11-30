import Foundation

public enum AppEnvironment: String, Codable, Sendable {
    case development
    case staging
    case production

    public var displayName: String {
        rawValue.capitalized
    }
}

public struct AppVersion: Codable, Equatable, Sendable {
    public let version: String
    public let build: String

    public init(version: String, build: String) {
        self.version = version
        self.build = build
    }

    public var displayName: String {
        "\(version) (\(build))"
    }
}
