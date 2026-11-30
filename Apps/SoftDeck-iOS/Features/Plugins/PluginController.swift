import Foundation
import Observation
import SoftDeckCore
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SoftDeckStorage

@MainActor
@Observable
final class PluginController {
    struct Choice: Identifiable {
        let reference: PluginActionReference
        let title: String
        let operation: PluginOperation
        var id: String {
            reference.id
        }
    }

    let store: SwiftDataLibrary
    let host: PluginVersion?
    let catalog = PluginCatalog.available()
    private(set) var installed: [PluginInstallation] = []
    private(set) var publishers: [PluginPublisher] = []
    private(set) var history: [PluginRun] = []
    private(set) var unsigned = false
    private(set) var choices: [Choice] = []
    private(set) var busy = false
    private(set) var message: String?
    private(set) var pendingIntegration = false
    private var worker: Task<Void, Never>?
    private var active = false
    private weak var integrations: IntegrationController?
    var problem: PluginFailure?

    init(store: SwiftDataLibrary, hostVersion: String) {
        self.store = store
        host = try? PluginVersion(hostVersion)
    }

    func reload() async {
        do {
            installed = try await store.installedPlugins()
            publishers = try await store.pluginPublishers()
            history = try await store.pluginHistory()
            unsigned = try await store.unsignedPluginsEnabled()
            if unsigned, !Self.localDeveloperAllowed {
                try await store.setUnsignedPluginsEnabled(false)
                unsigned = false
                installed = try await store.installedPlugins()
            }
            let enabled = installed.filter(\.enabled)
            var available: [Choice] = []
            for entry in enabled {
                for action in entry.release.manifest.actions {
                    let reference = PluginActionReference(plugin: entry.id, action: action.id)
                    if await (try? store.authorizePlugin(reference)) != nil {
                        available.append(Choice(reference: reference, title: action.name, operation: action.operation))
                    }
                }
            }
            choices = available
        } catch {
            problem = .unavailable
        }
    }

    func install(_ candidate: PluginRelease) async throws {
        guard let host else { throw PluginFailure.incompatible }
        let release: PluginRelease
        if let bytes = candidate.package {
            release = try PluginPackageVerifier.inspect(bytes, allowUnsigned: unsigned && Self.localDeveloperAllowed)
        } else {
            guard let builtIn = catalog.first(where: { $0 == candidate }) else { throw PluginFailure.invalidPackage }
            release = builtIn
        }
        try await store.installPlugin(release, platform: .iOS, host: host)
        invalidateWork()
        await reload()
    }

    static var localDeveloperAllowed: Bool {
        #if DEBUG
            true
        #else
            false
        #endif
    }

    func setUnsigned(_ enabled: Bool) async throws {
        guard Self.localDeveloperAllowed else { throw PluginFailure.unsignedDisabled }
        try await store.setUnsignedPluginsEnabled(enabled)
        if !enabled {
            invalidateWork()
        }
        await reload()
    }

    func trustPublisher(name: String, key: String) async throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.utf8.count <= 96,
              key.utf8.count <= 128, let raw = Data(base64Encoded: key) else { throw PluginFailure.invalidSignature }
        let id = try PluginPackageVerifier.fingerprint(raw)
        try await store.approvePluginPublisher(PluginPublisher(id: id, name: name, publicKey: raw))
        await reload()
    }

    func revokePublisher(_ id: String) async throws {
        try await store.revokePluginPublisher(id)
        invalidateWork()
        await reload()
    }

    func configure(
        _ item: PluginInstallation, grants: Set<PluginPermission>, integration: IntegrationID?, enable: Bool
    ) async throws {
        try await store.configurePlugin(item, grant: grants, integration: integration, enable: enable)
        invalidateWork()
        await reload()
    }

    func disable(_ id: PluginKey) async throws {
        try await store.disablePlugin(id)
        invalidateWork()
        await reload()
    }

    func uninstall(_ id: PluginKey) async throws {
        try await store.uninstallPlugin(id)
        invalidateWork()
        await reload()
    }

    func rollback(_ item: PluginInstallation) async throws {
        guard let bytes = item.previous?.package, let host else { throw PluginFailure.versionRejected }
        let previous = try PluginPackageVerifier.inspect(bytes, allowUnsigned: false)
        guard previous == item.previous, previous.manifest.minimumHost <= host,
              previous.manifest.platforms.contains(.iOS) else { throw PluginFailure.versionRejected }
        try await store.rollbackPlugin(item)
        invalidateWork()
        await reload()
    }

    func setActive(_ active: Bool) {
        self.active = active
        if !active {
            invalidateWork()
        }
    }

    func runFromDeck(_ reference: PluginActionReference, library: LibraryModel) async -> PluginRunStatus {
        guard active, !busy, !pendingIntegration, library.editingDeck == nil else { return .failed }
        busy = true
        message = nil
        problem = nil
        let task = Task { [weak self, weak library] in
            guard let self, let library else { return }
            await finishDeck(reference, library: library)
        }
        worker = task
        await task.value
        if pendingIntegration {
            return .reviewRequired
        }
        return problem == nil ? .succeeded : .failed
    }

    private func finishDeck(_ reference: PluginActionReference, library: LibraryModel) async {
        defer { worker = nil; busy = false }
        let status: PluginRunStatus
        do {
            status = try await execute(reference, library: library, fromMacro: false).status
        } catch {
            problem = error is CancellationError ? .cancelled : error as? PluginFailure ?? .actionFailed
            status = problem == .cancelled ? .cancelled : .failed
        }
        await record(reference, status: status)
    }

    func snapshotForMacro(
        _ references: Set<PluginActionReference>
    ) async throws -> [PluginActionReference: PluginInvocation] {
        var snapshot: [PluginActionReference: PluginInvocation] = [:]
        for reference in references {
            let item = try await store.authorizePlugin(reference)
            guard item.action.operation.allowedInMacro else { throw PluginFailure.permissionDenied }
            snapshot[reference] = item
        }
        return snapshot
    }

    func runFromMacro(_ invocation: PluginInvocation, library: LibraryModel) async throws -> ConfigurationValue? {
        let reference = invocation.reference
        guard active, !busy else { throw PluginFailure.busy }
        busy = true
        defer { busy = false }
        do {
            guard invocation.action.operation.allowedInMacro else { throw PluginFailure.permissionDenied }
            let result = try await execute(invocation, library: library, fromMacro: true)
            await record(reference, status: result.status)
            return result.value
        } catch {
            await record(reference, status: error is CancellationError ? .cancelled : .failed)
            throw error
        }
    }

    private func execute(
        _ reference: PluginActionReference, library: LibraryModel, fromMacro: Bool
    ) async throws -> PluginActionResult {
        let invocation = try await store.authorizePlugin(reference)
        return try await execute(invocation, library: library, fromMacro: fromMacro)
    }

    private func execute(
        _ invocation: PluginInvocation, library: LibraryModel, fromMacro: Bool
    ) async throws -> PluginActionResult {
        let target = library.macroSession
        return try await PluginRuntime().execute(invocation) { [weak self, weak library] value in
            guard let self, let library else { throw PluginFailure.unavailable }
            return try await perform(value, library: library, target: target, fromMacro: fromMacro)
        }
    }

    private func perform(
        _ invocation: PluginInvocation, library: LibraryModel, target: AuthenticatedSession?, fromMacro: Bool
    ) async throws -> PluginActionResult {
        try await store.checkPlugin(invocation)
        try Task.checkCancellation()
        guard active, library.editingDeck == nil else { throw PluginFailure.unavailable }
        switch invocation.action.operation {
        case .showMessage:
            message = invocation.action.message
            return PluginActionResult(value: invocation.action.message.map(ConfigurationValue.string))
        case .readCounter, .incrementCounter:
            let value = try await counter(invocation)
            message = String(value)
            return PluginActionResult(value: .integer(value))
        case .reviewHTTP, .reviewAI:
            guard !fromMacro, let id = invocation.integration else { throw PluginFailure.permissionDenied }
            try reviewIntegration(id, library: library, invocation: invocation)
            return PluginActionResult(status: .reviewRequired)
        case .volumeDown:
            guard !fromMacro, let target, library.macroSession == target else { throw PluginFailure.permissionDenied }
            try await library.control.executeAudio(.volumeDown)
            return PluginActionResult()
        }
    }

    private func counter(_ invocation: PluginInvocation) async throws -> Int64 {
        if invocation.action.operation == .readCounter {
            return try await store.readPluginCounter(invocation)
        }
        return try await store.incrementPluginCounter(invocation)
    }

    private func reviewIntegration(
        _ id: IntegrationID, library: LibraryModel, invocation: PluginInvocation
    ) throws {
        let integration = library.integrations
        let accepted = integration.requestPluginReview(id, revision: invocation.integrationRevision) { [store] in
            try await store.checkPlugin(invocation)
        }
        guard accepted else { throw PluginFailure.missingConfiguration }
        integrations = integration
        pendingIntegration = true
    }

    func completedReview() {
        pendingIntegration = false
        integrations = nil
    }

    private func invalidateWork() {
        message = nil
        worker?.cancel()
        integrations?.cancelPluginReview()
        completedReview()
    }

    private func record(_ reference: PluginActionReference, status: PluginRunStatus) async {
        let run = PluginRun(reference: reference, status: status)
        let save = Task { [store] in try await store.recordPlugin(run) }
        _ = try? await save.value
        history = await (try? store.pluginHistory()) ?? history
    }
}
