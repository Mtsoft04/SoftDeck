import Foundation

public enum PluginSource: String, Codable, Sendable {
    case builtIn, signed, localDeveloper
}

public struct PluginPublisher: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let publicKey: Data
    public let approvedAt: Date
    public var revoked: Bool

    public init(id: String, name: String, publicKey: Data, approvedAt: Date = Date(), revoked: Bool = false) {
        self.id = id
        self.name = name
        self.publicKey = publicKey
        self.approvedAt = approvedAt
        self.revoked = revoked
    }
}

public struct PluginRelease: Codable, Equatable, Sendable {
    public let manifest: PluginManifest
    public let source: PluginSource
    public let fingerprint: String?
    public let package: Data?

    public init(manifest: PluginManifest, source: PluginSource, fingerprint: String?, package: Data?) {
        self.manifest = manifest
        self.source = source
        self.fingerprint = fingerprint
        self.package = package
    }
}

public struct PluginInstallation: Identifiable, Codable, Equatable, Sendable {
    public var release: PluginRelease
    public var previous: PluginRelease?
    public let installationID: UUID
    public var highestVersion: PluginVersion
    public var revision: Int
    public var enabled: Bool
    public var grants: [PluginPermission]
    public var integration: IntegrationID?
    public var integrationRevision: Int?
    public var id: PluginKey {
        release.manifest.id
    }

    public init(release: PluginRelease, revision: Int = 1) {
        self.release = release
        installationID = UUID()
        highestVersion = release.manifest.version
        self.revision = revision
        enabled = false
        grants = []
    }
}

public enum PluginRunStatus: String, Codable, Equatable, Sendable {
    case succeeded, reviewRequired, failed, cancelled
}

public struct PluginActionResult: Equatable, Sendable {
    public let status: PluginRunStatus
    public let value: ConfigurationValue?

    public init(status: PluginRunStatus = .succeeded, value: ConfigurationValue? = nil) {
        self.status = status
        self.value = value
    }
}

public struct PluginRun: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let plugin: PluginKey
    public let action: String
    public let createdAt: Date
    public let status: PluginRunStatus

    public init(reference: PluginActionReference, status: PluginRunStatus, createdAt: Date = Date()) {
        id = UUID()
        plugin = reference.plugin
        action = reference.action
        self.createdAt = createdAt
        self.status = status
    }
}

public struct PluginInvocation: Equatable, Sendable {
    public let reference: PluginActionReference
    public let revision: Int
    public let installationID: UUID
    public let action: PluginActionDefinition
    public let integration: IntegrationID?
    public let integrationRevision: Int?

    public init(
        reference: PluginActionReference, revision: Int, installationID: UUID, action: PluginActionDefinition,
        integration: IntegrationID?, integrationRevision: Int?
    ) {
        self.reference = reference
        self.revision = revision
        self.installationID = installationID
        self.action = action
        self.integration = integration
        self.integrationRevision = integrationRevision
    }
}
