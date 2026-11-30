import Foundation
import Observation
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SoftDeckStorage

@MainActor
@Observable
final class IntegrationController {
    struct ReviewItem: Identifiable {
        let definition: IntegrationDefinition
        let target: URL
        var id: IntegrationID {
            definition.id
        }
    }

    struct Review: Identifiable {
        let id = UUID()
        let items: [ReviewItem]
        let startsMacro: Bool
        var pluginOwned = false
        let onConfirm: @MainActor () -> Void
    }

    private let store: SwiftDataLibrary
    private let vault: IntegrationVault
    private let client: IntegrationHTTP
    private(set) var environments: [IntegrationEnvironment] = []
    private(set) var definitions: [IntegrationDefinition] = []
    private(set) var history: [IntegrationRun] = []
    private(set) var output = ""
    private(set) var working = false
    private var worker: Task<Void, Never>?
    private var active = false
    private var runningFromPlugin = false
    var review: Review?
    var problem: IntegrationFailure?

    init(store: SwiftDataLibrary, credentials: any SecureStorage) {
        self.store = store
        let vault = IntegrationVault(storage: credentials)
        self.vault = vault
        client = IntegrationHTTP(vault: vault)
    }

    func reload() async {
        do {
            definitions = try await store.integrations()
            environments = try await store.integrationEnvironments()
            history = try await store.integrationRuns()
        } catch {
            problem = .unavailable
        }
    }

    func saveEnvironment(_ entry: IntegrationEnvironment) async throws {
        let endpoint = try IntegrationEndpoint(entry.origin)
        guard endpoint.url.path.isEmpty || endpoint.url.path == "/", endpoint.url.query == nil else {
            throw IntegrationFailure.invalidConfiguration
        }
        var checked = entry
        checked.name = checked.name.trimmingCharacters(in: .whitespacesAndNewlines)
        checked.origin = endpoint.origin
        try await store.saveIntegrationEnvironment(checked)
        await reload()
    }

    func removeEnvironment(_ id: EnvironmentID) async throws {
        try await store.deleteIntegrationEnvironment(id)
        await reload()
    }

    func endpoint(_ raw: String, replacingOriginWith environment: IntegrationEnvironment) -> String {
        guard var parts = URLComponents(string: raw), parts.host != nil,
              let target = URLComponents(string: environment.origin) else { return environment.origin }
        parts.scheme = target.scheme
        parts.host = target.host
        parts.port = target.port
        parts.user = nil
        parts.password = nil
        parts.fragment = nil
        return parts.string ?? environment.origin
    }

    func save(_ original: IntegrationDefinition, replacement: String, expected: Int?) async throws {
        var definition = original
        let target = try client.endpoint(for: definition)
        let old = definitions.first { $0.id == definition.id }
        let previous = old?.credential
        var created: CredentialID?
        if !replacement.isEmpty {
            let id = CredentialID()
            try await vault.replace(replacement, id: id, origin: target.origin)
            definition.credential = id
            created = id
        } else if !definition.kind.isAI, definition.authentication == .none {
            definition.credential = nil
        } else if let old {
            let sameOrigin = (try? client.endpoint(for: old).origin) == target.origin
            if !sameOrigin || old.kind != definition.kind || old.authentication != definition.authentication {
                definition.credential = nil
            }
        }
        do {
            _ = try await store.saveIntegration(definition, expectedRevision: expected)
        } catch {
            if let created {
                try? await vault.remove(created)
            }
            throw error
        }
        if let previous, previous != definition.credential {
            try? await vault.remove(previous)
        }
        await reload()
    }

    func delete(_ item: IntegrationDefinition) async throws {
        guard !working else { throw IntegrationFailure.busy }
        if let id = item.credential {
            try await vault.remove(id)
        }
        try await store.deleteIntegration(item.id)
        await reload()
    }

    func requestReview(_ id: IntegrationID, prompt _: String? = nil) {
        do {
            guard active, !working, review == nil else { throw IntegrationFailure.busy }
            guard let item = definitions.first(where: { $0.id == id }), item.enabled else {
                throw IntegrationFailure.disabled
            }
            let preview = try ReviewItem(definition: item, target: client.endpoint(for: item).url)
            output = ""
            problem = nil
            review = Review(items: [preview], startsMacro: false, onConfirm: { [weak self] in
                self?.start(item, outbound: preview.definition)
            })
        } catch {
            problem = error as? IntegrationFailure ?? .invalidConfiguration
        }
    }

    func requestMacroReview(
        _ ids: Set<IntegrationID>, onConfirm: @escaping @MainActor ([IntegrationID: IntegrationDefinition]) -> Void
    ) throws {
        guard active, !working, review == nil, (1 ... 16).contains(ids.count) else {
            throw IntegrationFailure.busy
        }
        let selected = definitions.filter { ids.contains($0.id) && $0.enabled }
        guard selected.count == ids.count else { throw IntegrationFailure.disabled }
        let previews = try selected.map { try ReviewItem(definition: $0, target: client.endpoint(for: $0).url) }
        let approved = Dictionary(uniqueKeysWithValues: selected.map { ($0.id, $0) })
        output = ""
        problem = nil
        review = Review(items: previews, startsMacro: true, onConfirm: { onConfirm(approved) })
    }

    func confirm(_ item: Review) {
        guard active, !working, review?.id == item.id else { return }
        review = nil
        item.onConfirm()
    }

    private func start(
        _ definition: IntegrationDefinition, outbound: IntegrationDefinition,
        authorize: (@Sendable () async throws -> Void)? = nil
    ) {
        working = true
        runningFromPlugin = authorize != nil
        worker = Task { [weak self] in
            await self?.execute(definition, outbound: outbound, authorize: authorize)
        }
    }

    func setActive(_ active: Bool) {
        self.active = active
        if !active {
            review = nil
            cancel()
        }
    }

    func dismissAssistant() {
        review = nil
        cancel()
        output = ""
    }

    func cancel() {
        worker?.cancel()
    }

    func executeFromMacro(_ definition: IntegrationDefinition) async throws -> ConfigurationValue? {
        try Task.checkCancellation()
        guard active, !working else { throw IntegrationFailure.busy }
        working = true
        defer { working = false }
        let token = try await store.reserveIntegration(definition)
        let result = await perform(definition, run: token)
        let save = Task { [store] in try await store.finishIntegration(result.run) }
        try await save.value
        await reload()
        if let failure = result.run.failure {
            throw failure
        }
        return result.value
    }

    private func execute(
        _ definition: IntegrationDefinition, outbound: IntegrationDefinition,
        authorize: (@Sendable () async throws -> Void)?
    ) async {
        defer {
            worker = nil
            working = false
            runningFromPlugin = false
        }
        do {
            try await authorize?()
            let run = try await store.reserveIntegration(definition)
            let job = Task<(run: IntegrationRun, value: ConfigurationValue?), Never> { [weak self] in
                guard let self else { return (run, nil) }
                do {
                    try await authorize?()
                    return await perform(outbound, run: run)
                } catch {
                    var denied = run
                    denied.failure = .authorizationRequired
                    problem = .authorizationRequired
                    return (denied, nil)
                }
            }
            let completed = await withTaskCancellationHandler {
                await job.value
            } onCancel: {
                job.cancel()
            }
            let saveResult = Task { [store] in try await store.finishIntegration(completed.run) }
            try await saveResult.value
        } catch {
            if !(error is CancellationError) {
                problem = error as? IntegrationFailure ?? .unavailable
            }
        }
        await reload()
    }

    private func perform(
        _ definition: IntegrationDefinition, run: IntegrationRun
    ) async -> (run: IntegrationRun, value: ConfigurationValue?) {
        var result = run
        do {
            let response = try await client.execute(definition) { [weak self] value in
                await self?.show(value)
            }
            output = response.text
            result.status = response.status
            result.inputTokens = response.inputTokens
            result.outputTokens = response.outputTokens
            return (result, response.value)
        } catch {
            let failure = error is CancellationError ? .unknownOutcome : error as? IntegrationFailure ?? .unavailable
            problem = failure
            result.failure = failure
        }
        return (result, nil)
    }

    private func show(_ text: String) {
        if active {
            output = text
        }
    }
}

extension IntegrationController {
    func requestPluginReview(
        _ id: IntegrationID, revision: Int?, authorize: @escaping @Sendable () async throws -> Void
    ) -> Bool {
        guard active, !working, review == nil,
              let item = definitions.first(where: { $0.id == id && $0.enabled && $0.revision == revision }),
              let target = try? client.endpoint(for: item).url else { return false }
        let preview = ReviewItem(definition: item, target: target)
        output = ""
        problem = nil
        review = Review(items: [preview], startsMacro: false, pluginOwned: true, onConfirm: { [weak self] in
            self?.start(item, outbound: item, authorize: authorize)
        })
        return true
    }

    func cancelPluginReview() {
        if review?.pluginOwned == true {
            review = nil
        }
        if runningFromPlugin {
            cancel()
        }
    }
}
