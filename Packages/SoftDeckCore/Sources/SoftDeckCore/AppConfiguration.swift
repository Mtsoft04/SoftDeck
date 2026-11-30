import Foundation
import SoftDeckModels

public struct FeatureFlags: Equatable, Sendable {
    public let diagnosticsEnabled: Bool

    public init(diagnosticsEnabled: Bool) {
        self.diagnosticsEnabled = diagnosticsEnabled
    }
}

public struct AppConfiguration: Sendable {
    public let displayName: String
    public let environment: AppEnvironment
    public let version: AppVersion
    public let logLevel: LogLevel
    public let features: FeatureFlags

    public init(infoDictionary: [String: Any], fallbackDisplayName: String) {
        displayName = infoDictionary["CFBundleDisplayName"] as? String ?? fallbackDisplayName
        environment = (infoDictionary["SoftDeckEnvironment"] as? String)
            .flatMap(AppEnvironment.init(rawValue:)) ?? .production
        version = AppVersion(
            version: infoDictionary["CFBundleShortVersionString"] as? String ?? "Unknown",
            build: infoDictionary["CFBundleVersion"] as? String ?? "Unknown"
        )
        logLevel = (infoDictionary["SoftDeckLogLevel"] as? String)
            .flatMap(LogLevel.init(rawValue:)) ?? .error
        let diagnostics = infoDictionary["SoftDeckDiagnosticsEnabled"] as? String
        features = FeatureFlags(diagnosticsEnabled: diagnostics == "YES")
    }
}
