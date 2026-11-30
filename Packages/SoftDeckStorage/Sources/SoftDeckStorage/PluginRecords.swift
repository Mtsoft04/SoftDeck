import Foundation
import SoftDeckModels

struct PluginRecords: Codable, Sendable {
    struct Identity: Codable, Sendable {
        let source: PluginSource
        let fingerprint: String?
        let highest: PluginVersion
    }

    var identities: [PluginKey: Identity]?
    var installed: [PluginKey: PluginInstallation] = [:]
    var publishers: [String: PluginPublisher] = [:]
    var counters: [PluginKey: Int64] = [:]
    var history: [PluginRun] = []
    var allowUnsigned = false

    func validate() throws {
        guard installed.count <= 48, publishers.count <= 48, history.count <= 200,
              (identities?.count ?? 0) <= 256,
              counters.keys.allSatisfy({ installed[$0] != nil }), counters.values.allSatisfy({ $0 >= 0 })
        else { throw PluginFailure.invalidManifest }
        for (id, installation) in installed {
            try installation.release.manifest.validate()
            guard id == installation.id, installation.revision > 0,
                  installation.highestVersion >= installation.release.manifest.version,
                  Set(installation.grants).isSubset(of: Set(installation.release.manifest.permissions)),
                  Set(installation.grants).count == installation.grants.count
            else { throw PluginFailure.invalidManifest }
        }
        for (id, publisher) in publishers {
            guard publisher.id == id, id.utf8.count == 64, publisher.publicKey.count == 32,
                  !publisher.name.isEmpty, publisher.name.utf8.count <= 96 else { throw PluginFailure.invalidManifest }
        }
    }

    func trust(_ release: PluginRelease) throws {
        switch release.source {
        case .builtIn:
            guard release.manifest.id.isReserved, release.package == nil else { throw PluginFailure.identityConflict }
        case .localDeveloper:
            guard allowUnsigned else { throw PluginFailure.unsignedDisabled }
            guard !release.manifest.id.isReserved, release.package != nil, release.fingerprint == nil,
                  release.manifest.dependencies.isEmpty else { throw PluginFailure.invalidPackage }
            guard release.manifest.actions.allSatisfy({ $0.operation == .showMessage }) else {
                throw PluginFailure.permissionDenied
            }
        case .signed:
            guard !release.manifest.id.isReserved, release.package != nil else { throw PluginFailure.invalidPackage }
            guard let id = release.fingerprint, let publisher = publishers[id] else {
                throw PluginFailure.untrustedPublisher
            }
            guard !publisher.revoked else { throw PluginFailure.revokedPublisher }
        }
    }

    func checkDependencies(_ id: PluginKey, active: Bool) throws {
        var memo: [PluginKey: Int] = [:]
        _ = try dependencyDepth(id, active: active, path: [], memo: &memo)
    }

    private func dependencyDepth(
        _ id: PluginKey, active: Bool, path: Set<PluginKey>, memo: inout [PluginKey: Int]
    ) throws -> Int {
        guard !path.contains(id), path.count < 8 else { throw PluginFailure.dependencyCycle }
        if let depth = memo[id] {
            guard path.count + depth <= 8 else { throw PluginFailure.dependencyCycle }
            return depth
        }
        guard let parent = installed[id] else { throw PluginFailure.missingDependency }
        var deepest = 1
        for dependency in parent.release.manifest.dependencies {
            guard let item = installed[dependency.id], item.release.manifest.version >= dependency.minimumVersion else {
                throw PluginFailure.missingDependency
            }
            if active {
                guard item.enabled else { throw PluginFailure.missingDependency }
                try trust(item.release)
            }
            let depth = try dependencyDepth(dependency.id, active: active, path: path.union([id]), memo: &memo)
            deepest = max(deepest, depth + 1)
        }
        memo[id] = deepest
        return deepest
    }

    func invocation(_ reference: PluginActionReference) throws -> PluginInvocation {
        guard let plugin = installed[reference.plugin], plugin.enabled,
              let action = plugin.release.manifest.actions.first(where: { $0.id == reference.action })
        else {
            throw PluginFailure.unavailable
        }
        try trust(plugin.release)
        try checkDependencies(reference.plugin, active: true)
        guard plugin.grants.contains(action.operation.permission) else { throw PluginFailure.permissionDenied }
        if action.operation.hasIntegration, plugin.integration == nil {
            throw PluginFailure.missingConfiguration
        }
        return PluginInvocation(reference: reference, revision: plugin.revision, installationID: plugin.installationID,
                                action: action, integration: plugin.integration,
                                integrationRevision: plugin.integrationRevision)
    }

    mutating func disable(_ id: PluginKey) {
        guard var current = installed[id] else { return }
        current.enabled = false
        current.grants = []
        installed[id] = current
    }
}

public extension SwiftDataLibrary {
    func installedPlugins() throws -> [PluginInstallation] {
        try current().plugins.installed.values.sorted { $0.release.manifest.name < $1.release.manifest.name }
    }

    func pluginPublishers() throws -> [PluginPublisher] {
        try current().plugins.publishers.values.sorted { $0.name < $1.name }
    }

    func pluginHistory() throws -> [PluginRun] {
        try current().plugins.history
    }

    func unsignedPluginsEnabled() throws -> Bool {
        try current().plugins.allowUnsigned
    }

    func setUnsignedPluginsEnabled(_ enabled: Bool) throws {
        try commit { state in
            state.plugins.allowUnsigned = enabled
            if !enabled {
                for item in state.plugins.installed.values where item.release.source == .localDeveloper {
                    state.plugins.disable(item.id)
                }
            }
        }
    }

    func approvePluginPublisher(_ publisher: PluginPublisher) throws {
        try commit { state in
            guard state.plugins.publishers[publisher.id] == nil, !publisher.revoked else {
                throw PluginFailure.identityConflict
            }
            state.plugins.publishers[publisher.id] = publisher
        }
    }

    func revokePluginPublisher(_ id: String) throws {
        try commit { state in
            state.plugins.publishers[id]?.revoked = true
            for item in state.plugins.installed.values where item.release.fingerprint == id {
                state.plugins.disable(item.id)
            }
        }
    }

    func installPlugin(_ release: PluginRelease, platform: DevicePlatform, host: PluginVersion) throws {
        let definition = release.manifest
        try definition.validate()
        guard definition.platforms.contains(platform), definition.minimumHost <= host else {
            throw PluginFailure.incompatible
        }
        try commit { state in
            try state.plugins.trust(release)
            let previous = state.plugins.installed[definition.id]
            let identity = state.plugins.identities?[definition.id]
            if let identity {
                guard identity.source == release.source, identity.fingerprint == release.fingerprint else {
                    throw PluginFailure.identityConflict
                }
                guard definition.version >= identity.highest else { throw PluginFailure.versionRejected }
            }
            var next = PluginInstallation(release: release)
            if let previous {
                let sameSource = previous.release.source == release.source
                let sameKey = previous.release.fingerprint == release.fingerprint
                guard sameSource, sameKey else { throw PluginFailure.identityConflict }
                guard definition.version > previous.highestVersion else { throw PluginFailure.versionRejected }
                next.previous = previous.release
            }
            var identities = state.plugins.identities ?? [:]
            identities[definition.id] = PluginRecords.Identity(source: release.source, fingerprint: release.fingerprint,
                                                               highest: definition.version)
            state.plugins.identities = identities
            state.plugins.installed[definition.id] = next
            try state.plugins.checkDependencies(definition.id, active: false)
            for item in state.plugins.installed.values where item.release.manifest.dependencies.contains(where: {
                $0.id == definition.id
            }) {
                try state.plugins.checkDependencies(item.id, active: false)
            }
        }
    }

    func configurePlugin(
        _ plugin: PluginInstallation, grant permissions: Set<PluginPermission>, integration: IntegrationID?,
        enable: Bool
    ) throws {
        try commit { state in
            guard var item = state.plugins.installed[plugin.id], item == plugin, item.revision < Int.max else {
                throw PluginFailure.unavailable
            }
            try state.plugins.trust(item.release)
            guard permissions.isSubset(of: Set(item.release.manifest.permissions)) else {
                throw PluginFailure.permissionDenied
            }
            if enable {
                try state.plugins.checkDependencies(item.id, active: true)
            }
            item.integration = nil
            item.integrationRevision = nil
            if let integration {
                guard let definition = state.integrations.definitions[integration], definition.enabled else {
                    throw PluginFailure.missingConfiguration
                }
                item.integration = integration
                item.integrationRevision = definition.revision
            }
            item.grants = permissions.sorted { $0.rawValue < $1.rawValue }
            item.enabled = enable
            item.revision += 1
            state.plugins.installed[item.id] = item
        }
    }

    func disablePlugin(_ id: PluginKey) throws {
        try commit { state in
            guard let current = state.plugins.installed[id], current.revision < Int.max else {
                throw PluginFailure.unavailable
            }
            state.plugins.disable(id)
            state.plugins.installed[id]?.revision += 1
        }
    }

    func rollbackPlugin(_ candidate: PluginInstallation) throws {
        try commit { state in
            guard var item = state.plugins.installed[candidate.id], item == candidate, item.revision < Int.max,
                  let previous = item.previous, previous.source == .signed,
                  previous.fingerprint == item.release.fingerprint,
                  Set(previous.manifest.permissions).isSubset(of: Set(item.release.manifest.permissions))
            else { throw PluginFailure.versionRejected }
            try state.plugins.trust(previous)
            item.release = previous
            item.previous = nil
            item.revision += 1
            item.enabled = false
            item.grants = []
            state.plugins.installed[item.id] = item
            for id in state.plugins.installed.keys {
                try state.plugins.checkDependencies(id, active: false)
            }
        }
    }

    func uninstallPlugin(_ id: PluginKey) throws {
        try commit { state in
            guard state.plugins.installed[id] != nil else { throw PluginFailure.unavailable }
            guard !state.plugins.installed.values.contains(where: { entry in
                entry.release.manifest.dependencies.contains { $0.id == id }
            }) else { throw PluginFailure.missingDependency }
            state.plugins.installed[id] = nil
            state.plugins.counters[id] = nil
        }
    }

    func authorizePlugin(_ reference: PluginActionReference) throws -> PluginInvocation {
        try Task.checkCancellation()
        let state = try current()
        let invocation = try state.plugins.invocation(reference)
        if invocation.action.operation.hasIntegration {
            guard let id = invocation.integration, let integration = state.integrations.definitions[id],
                  integration.enabled, integration.revision == invocation.integrationRevision,
                  integration.kind.isAI == (invocation.action.operation == .reviewAI)
            else { throw PluginFailure.missingConfiguration }
        }
        return invocation
    }

    func checkPlugin(_ invocation: PluginInvocation) throws {
        guard try authorizePlugin(invocation.reference) == invocation else { throw PluginFailure.permissionDenied }
    }

    func readPluginCounter(_ invocation: PluginInvocation) throws -> Int64 {
        guard invocation.action.operation == .readCounter else { throw PluginFailure.permissionDenied }
        try checkPlugin(invocation)
        return try current().plugins.counters[invocation.reference.plugin, default: 0]
    }

    func incrementPluginCounter(_ invocation: PluginInvocation) throws -> Int64 {
        guard invocation.action.operation == .incrementCounter else { throw PluginFailure.permissionDenied }
        return try commit { state in
            guard try state.plugins.invocation(invocation.reference) == invocation else {
                throw PluginFailure.permissionDenied
            }
            let current = state.plugins.counters[invocation.reference.plugin, default: 0]
            guard current < Int64.max else { throw PluginFailure.actionFailed }
            state.plugins.counters[invocation.reference.plugin] = current + 1
            return current + 1
        }
    }

    func recordPlugin(_ run: PluginRun) throws {
        try commit { state in
            state.plugins.history = [run] + state.plugins.history.prefix(199)
        }
    }
}
