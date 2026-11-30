import Foundation
import SoftDeckModels
@testable import SoftDeckStorage
import Testing

private func counterRelease(
    _ id: String, version: String = "1.0.0", dependencies: [PluginDependency] = [],
    source: PluginSource = .builtIn, fingerprint: String? = nil
) throws -> PluginRelease {
    let manifest = try PluginManifest(
        id: PluginKey(id), version: PluginVersion(version), name: "Counter", summary: "Count actions.",
        publisher: "Fixture", category: .utilities, minimumHost: PluginVersion("1.0.0"),
        platforms: [.iOS], permissions: [.readStorage, .writeStorage], dependencies: dependencies,
        actions: [
            .init(id: "increment", name: "Increment", operation: .incrementCounter),
            .init(id: "read", name: "Read", operation: .readCounter),
        ]
    )
    return PluginRelease(manifest: manifest, source: source, fingerprint: fingerprint,
                         package: source == .builtIn ? nil : Data([1]))
}

private func install(_ item: PluginRelease, _ store: SwiftDataLibrary) async throws {
    try await store.installPlugin(item, platform: .iOS, host: PluginVersion("1.0.0"))
}

@Test func pluginPermitsOnlyExplicitGrantsAndIsolatesCounters() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let first = try counterRelease("com.softdeck.first")
    let second = try counterRelease("com.softdeck.second")
    try await install(first, store)
    try await install(second, store)
    let inc = PluginActionReference(plugin: first.manifest.id, action: "increment")
    await #expect(throws: PluginFailure.unavailable) { try await store.authorizePlugin(inc) }
    let installed = try await store.installedPlugins()
    for item in installed {
        try await store.configurePlugin(item, grant: [.readStorage, .writeStorage], integration: nil, enable: true)
    }
    let operation = try await store.authorizePlugin(inc)
    #expect(try await store.incrementPluginCounter(operation) == 1)
    let own = try await store.authorizePlugin(.init(plugin: first.manifest.id, action: "read"))
    let neighbor = try await store.authorizePlugin(.init(plugin: second.manifest.id, action: "read"))
    #expect(try await store.readPluginCounter(own) == 1)
    #expect(try await store.readPluginCounter(neighbor) == 0)
    let changed = try #require(try await store.installedPlugins().first { $0.id == first.manifest.id })
    try await store.configurePlugin(changed, grant: [.readStorage], integration: nil, enable: true)
    await #expect(throws: PluginFailure.permissionDenied) { try await store.incrementPluginCounter(operation) }
}

@Test func pluginDependencyChecksCompatibilityAndRejectsCyclesWithoutMutation() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let version = try PluginVersion("1.0.0")
    let base = try counterRelease("com.softdeck.base")
    let dependent = try counterRelease("com.softdeck.dependent",
                                       dependencies: [.init(id: base.manifest.id, minimumVersion: version)])
    await #expect(throws: PluginFailure.missingDependency) { try await install(dependent, store) }
    await #expect(throws: PluginFailure.incompatible) {
        try await store.installPlugin(base, platform: .macOS, host: version)
    }
    try await install(base, store)
    try await install(dependent, store)
    let cycle = try counterRelease("com.softdeck.base", version: "2.0.0",
                                   dependencies: [.init(id: dependent.manifest.id, minimumVersion: version)])
    await #expect(throws: PluginFailure.dependencyCycle) { try await install(cycle, store) }
    #expect(try await store.installedPlugins().first { $0.id == base.manifest.id }?.release == base)
}

@Test func pluginUpdatesDoNotRestoreGrantsAndUninstallDoesNotReleaseIdentity() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let fingerprint = String(repeating: "a", count: 64)
    let other = String(repeating: "b", count: 64)
    let id = "com.example.plug"
    let older = try counterRelease(id, source: .signed, fingerprint: fingerprint)
    await #expect(throws: PluginFailure.untrustedPublisher) { try await install(older, store) }
    for key in [fingerprint, other] {
        let publisher = PluginPublisher(id: key, name: "Fixture", publicKey: Data(repeating: 0, count: 32))
        try await store.approvePluginPublisher(publisher)
    }
    try await install(older, store)
    let first = try #require(try await store.installedPlugins().first)
    try await store.configurePlugin(first, grant: [.writeStorage], integration: nil, enable: true)
    let updated = try counterRelease(id, version: "2.0.0", source: .signed, fingerprint: fingerprint)
    try await install(updated, store)
    let second = try #require(try await store.installedPlugins().first)
    #expect(second.grants.isEmpty)
    #expect(!second.enabled)
    try await store.rollbackPlugin(second)
    let rolledBack = try #require(try await store.installedPlugins().first)
    #expect(rolledBack.release == older)
    #expect(rolledBack.highestVersion == updated.manifest.version)
    try await store.uninstallPlugin(older.manifest.id)
    let replacement = try counterRelease(id, version: "3.0.0", source: .signed, fingerprint: other)
    await #expect(throws: PluginFailure.identityConflict) { try await install(replacement, store) }
    await #expect(throws: PluginFailure.versionRejected) { try await install(older, store) }
    try await store.revokePluginPublisher(fingerprint)
    await #expect(throws: PluginFailure.revokedPublisher) { try await install(updated, store) }
}

@Test func earlierLibraryArchivesLoadWithoutPluginState() throws {
    let archive = try JSONEncoder().encode(LibraryArchive(LocalLibraryState()))
    var values = try #require(try JSONSerialization.jsonObject(with: archive) as? [String: Any])
    values["plugins"] = nil
    let restored = try JSONDecoder().decode(LibraryArchive.self, from: JSONSerialization.data(withJSONObject: values))
    #expect(try restored.restored().plugins.installed.isEmpty)
}

@Test func pluginIntegrationGrantIsBoundToASavedRequestRevision() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let id = try PluginKey("com.softdeck.http")
    let version = try PluginVersion("1.0.0")
    let manifest = PluginManifest(
        id: id, version: version, name: "API", summary: "Review request", publisher: "Fixture",
        category: .integrations, minimumHost: version, platforms: [.iOS], permissions: [.http],
        actions: [.init(id: "review", name: "Review", operation: .reviewHTTP)]
    )
    try await install(PluginRelease(manifest: manifest, source: .builtIn, fingerprint: nil, package: nil), store)
    var draft = IntegrationDefinition()
    draft.name = "Status"
    draft.endpoint = "https://example.com/status"
    let integration = try await store.saveIntegration(draft, expectedRevision: nil)
    let plugin = try #require(try await store.installedPlugins().first)
    try await store.configurePlugin(plugin, grant: [.http], integration: integration.id, enable: true)
    let reference = PluginActionReference(plugin: id, action: "review")
    let invocation = try await store.authorizePlugin(reference)
    #expect(invocation.integrationRevision == integration.revision)
    var changed = integration
    changed.endpoint = "https://other.example.com/status"
    _ = try await store.saveIntegration(changed, expectedRevision: integration.revision)
    await #expect(throws: PluginFailure.missingConfiguration) { try await store.checkPlugin(invocation) }
}
