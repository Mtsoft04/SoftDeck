import Foundation
import Observation
import SoftDeckCore
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage

@MainActor
@Observable
final class MacroController {
    struct Job: Identifiable {
        let run: MacroRunRecord
        let plan: MacroExecutionPlan
        let dispatch: MacroDispatch
        let target: AuthenticatedSession?
        let simulation: Bool
        let targetName: String?
        let admitted = ContinuousClock.now
        var id: ExecutionID {
            run.id
        }
    }

    let store: SwiftDataLibrary
    private(set) var definitions: [MacroDefinition] = []
    private(set) var history: [MacroRunRecord] = []
    private(set) var pending: [Job] = []
    private(set) var current: MacroProgress?
    private(set) var currentIsSimulation = false
    private(set) var notification: String?
    private var active: Job?
    private var work: Task<MacroRunRecord, Never>?
    private var cancellation: MacroRunStatus?
    private var foreground = false
    private var admitting = false
    private var lastAudio: ContinuousClock.Instant?
    var problem: String?

    init(store: SwiftDataLibrary) {
        self.store = store
    }

    func refresh() async throws {
        definitions = try await store.macros()
        history = try await store.macroHistory()
    }

    var busy: Bool {
        active != nil || !pending.isEmpty
    }

    var name: String? {
        active?.plan.root.name ?? definitions.first(where: { $0.id == current?.run.macroID })?.name
    }

    var targetName: String? {
        active?.targetName
    }

    func enqueue(
        _ id: MacroID, library: LibraryModel, simulation: Bool = false,
        approved: [IntegrationID: IntegrationDefinition] = [:], reviewedPlan: MacroExecutionPlan? = nil
    ) async -> Bool {
        guard foreground, library.editingDeck == nil, !admitting, pending.count < 20, !contains(id) else {
            problem = localized("This macro is already running or cannot be queued.")
            return false
        }
        admitting = true
        defer { admitting = false }
        problem = nil
        do {
            let plan = try await compile(id)
            if !simulation, !plan.integrationIDs.isEmpty {
                if approved.isEmpty {
                    let integrations = library.integrations
                    try integrations.requestMacroReview(plan.integrationIDs) { [weak self, weak library] items in
                        guard let self, let library else { return }
                        Task {
                            _ = await self.enqueue(id, library: library, approved: items, reviewedPlan: plan)
                        }
                    }
                    return true
                }
                guard reviewedPlan?.definitions == plan.definitions,
                      Set(approved.keys) == plan.integrationIDs else { throw MacroRuntimeError.denied }
            } else if reviewedPlan != nil {
                throw MacroRuntimeError.denied
            }
            let target = library.macroSession
            guard simulation || !plan.hasRemoteActions || target != nil else { throw MacroRuntimeError.unavailable }
            let record = MacroRunRecord(macroID: id, revision: plan.root.metadata.revision)
            let plugins = simulation ? [:] : try await library.plugins.snapshotForMacro(plan.pluginActions)
            let dispatch = makeDispatch(library, target: target, requiresAgent: plan.hasRemoteActions,
                                        approved: approved, plugins: plugins)
            let job = Job(run: record, plan: plan, dispatch: dispatch,
                          target: plan.hasRemoteActions && !simulation ? target : nil, simulation: simulation,
                          targetName: plan.hasRemoteActions && !simulation ? library.control.name : nil)
            if !simulation {
                try await store.beginMacroRun(record)
            }
            guard foreground, library.editingDeck == nil, job.target.map({ $0 == library.macroSession }) ?? true else {
                await finishQueued(job, as: .interrupted)
                return false
            }
            pending.append(job)
            startNext()
            return true
        } catch {
            problem = localized("This macro is disabled, invalid, or needs an authenticated Agent.")
            return false
        }
    }

    func compile(_ id: MacroID) async throws -> MacroExecutionPlan {
        let items = try await store.macros()
        return try MacroExecutionPlan(root: id, definitions: items, classify: Self.classify)
    }

    nonisolated static func classify(_ binding: ActionBinding) -> MacroActionAccess? {
        guard binding.isEnabled, binding.trigger == .press else { return nil }
        if LocalNavigation(binding: binding) != nil || IntegrationID(binding: binding) != nil {
            return .local
        }
        if PluginActionReference(binding: binding) != nil {
            return .local
        }
        if ResourceBinding(binding) != nil { return .remote }
        if binding.configuration.values.isEmpty, ControlAudioAction(bindingID: binding.typeID.rawValue) != nil {
            return .remote
        }
        return nil
    }

    nonisolated static func isPortable(_ binding: ActionBinding) -> Bool {
        switch LocalNavigation(binding: binding) {
        case .home, .back: true
        default: classify(binding) == .remote
        }
    }

    private func contains(_ id: MacroID) -> Bool {
        active?.run.macroID == id || pending.contains { $0.run.macroID == id }
    }

    func cancel(_ id: ExecutionID) {
        if active?.id == id {
            interruptActive(as: .cancelled)
        } else if let index = pending.firstIndex(where: { $0.id == id }) {
            let job = pending.remove(at: index)
            Task { await finishQueued(job, as: .cancelled) }
        }
    }

    func setForeground(_ value: Bool) {
        foreground = value
        if value {
            startNext()
        } else {
            interruptActive(as: .interrupted)
            interruptQueued { _ in true }
        }
    }

    func editorOpened() {
        interruptActive(as: .interrupted)
        interruptQueued { _ in true }
    }

    func sessionChanged(_ session: AuthenticatedSession?) {
        if let target = active?.target, target != session {
            interruptActive(as: .interrupted)
        }
        interruptQueued { $0.target.map { $0 != session } ?? false }
    }

    private func interruptActive(as status: MacroRunStatus) {
        guard let running = current, !running.run.status.isTerminal, work != nil, cancellation == nil else { return }
        cancellation = status
        work?.cancel()
        var record = running.run
        record.status = .cancelling
        current = MacroProgress(run: record, step: running.step)
    }

    private func interruptQueued(where shouldStop: (Job) -> Bool) {
        let cancelled = pending.filter(shouldStop)
        pending.removeAll(where: shouldStop)
        if !cancelled.isEmpty {
            Task {
                for job in cancelled {
                    await finishQueued(job, as: .interrupted)
                }
            }
        }
    }

    private func startNext() {
        guard foreground, active == nil, !pending.isEmpty else { return }
        let job = pending.removeFirst()
        active = job
        currentIsSimulation = job.simulation
        current = MacroProgress(run: job.run, step: nil)
        cancellation = nil
        notification = nil
        if job.admitted.duration(to: .now) >= .seconds(60) {
            Task {
                await finishQueued(job, as: .timedOut)
                active = nil
                startNext()
            }
            return
        }
        let task = Task { [weak self] in
            let progress: @Sendable (MacroProgress) async -> Void = { [weak self] update in
                await self?.apply(update)
            }
            return await MacroRuntime().run(job.plan, as: job.run, dispatch: job.dispatch,
                                            simulation: job.simulation, progress: progress)
        }
        work = task
        Task { [weak self] in
            let outcome = await task.value
            await self?.finished(job, outcome: outcome)
        }
    }

    private func apply(_ update: MacroProgress) {
        guard current?.run.id == update.run.id, update.run.sequence >= (current?.run.sequence ?? 0),
              cancellation == nil || update.run.status.isTerminal else { return }
        current = update
    }

    private func finished(_ job: Job, outcome: MacroRunRecord) async {
        var result = outcome
        if let cancellation, result.status == .cancelled {
            result.status = cancellation
        }
        current = MacroProgress(run: result, step: nil)
        if !job.simulation {
            await persist(result)
        }
        work = nil
        active = nil
        cancellation = nil
        startNext()
    }

    private func finishQueued(_ job: Job, as status: MacroRunStatus) async {
        var record = job.run
        record.status = status
        record.finishedAt = max(Date(), record.startedAt)
        if current?.run.id == job.id {
            current = MacroProgress(run: record, step: nil)
        }
        if !job.simulation {
            await persist(record)
        }
    }

    private func persist(_ record: MacroRunRecord) async {
        do {
            try await store.finishMacroRun(record)
            history = try await store.macroHistory()
        } catch {
            problem = localized("Could not save macro history.")
        }
    }
}

private extension MacroController {
    private func makeDispatch(
        _ library: LibraryModel, target: AuthenticatedSession?, requiresAgent: Bool,
        approved: [IntegrationID: IntegrationDefinition], plugins: [PluginActionReference: PluginInvocation]
    ) -> MacroDispatch {
        MacroDispatch(action: { [weak self, weak library] binding in
            guard let self, let library else { throw MacroRuntimeError.interrupted }
            try await dispatch(binding, library: library, target: target)
        }, connected: { [weak library] in
            guard let target else { return false }
            return await library?.macroSession == target
        }, notify: { [weak self] message in
            await self?.showNotification(message)
        }, integration: { [weak self, weak library] id in
            guard let self, let library, let item = approved[id] else { throw MacroRuntimeError.denied }
            return try await executeIntegration(item, library: library, target: requiresAgent ? target : nil)
        }, plugin: { [weak library] reference in
            guard let library, let invocation = plugins[reference] else { throw MacroRuntimeError.denied }
            do {
                return try await library.plugins.runFromMacro(invocation, library: library)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw MacroRuntimeError.denied
            }
        })
    }

    private func executeIntegration(
        _ item: IntegrationDefinition, library: LibraryModel, target: AuthenticatedSession?
    ) async throws -> ConfigurationValue? {
        guard foreground, library.editingDeck == nil,
              target == nil || library.macroSession == target else { throw MacroRuntimeError.denied }
        do {
            return try await library.integrations.executeFromMacro(item)
        } catch let failure as IntegrationFailure {
            switch failure {
            case .unknownOutcome, .invalidResponse, .responseTooLarge, .blockedRedirect:
                throw MacroRuntimeError.unknownOutcome
            case .invalidCredential, .invalidConfiguration:
                throw MacroRuntimeError.denied
            default:
                throw MacroRuntimeError.actionFailed
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw MacroRuntimeError.actionFailed
        }
    }

    private func showNotification(_ message: String) {
        notification = message
    }

    private func dispatch(_ binding: ActionBinding, library: LibraryModel, target: AuthenticatedSession?) async throws {
        try Task.checkCancellation()
        guard foreground, library.editingDeck == nil else { throw MacroRuntimeError.interrupted }
        if let local = LocalNavigation(binding: binding) {
            try await library.navigateMacro(local)
            return
        }
        guard Self.classify(binding) == .remote, let target, library.macroSession == target else {
            throw MacroRuntimeError.interrupted
        }
        try await paceAudio()
        guard foreground, library.macroSession == target, library.editingDeck == nil, !Task.isCancelled else {
            throw MacroRuntimeError.interrupted
        }
        lastAudio = .now
        do {
            if let resource = ResourceBinding(binding) {
                guard resource.agentID == target.deviceID else { throw MacroRuntimeError.denied }
                try await library.control.openResource(resource)
            } else if let audio = ControlAudioAction(bindingID: binding.typeID.rawValue) {
                try await library.control.executeAudio(audio)
            } else {
                throw MacroRuntimeError.denied
            }
        } catch let failure as ControlFailure {
            throw classifyAudioFailure(failure)
        }
    }

    private func paceAudio() async throws {
        if let lastAudio {
            let remaining = Duration.milliseconds(375) - lastAudio.duration(to: .now)
            if remaining > .zero {
                do {
                    try await Task.sleep(for: remaining)
                } catch is CancellationError {
                    throw MacroRuntimeError.interrupted
                }
            }
        }
    }

    private func classifyAudioFailure(_ failure: ControlFailure) -> MacroRuntimeError {
        switch failure {
        case .unauthorized, .deviceRevoked, .deviceNotTrusted, .methodNotSupported: .denied
        case .requestTimeout, .sessionClosed, .networkUnavailable, .internalError, .invalidMessage: .unknownOutcome
        default: .actionFailed
        }
    }
}

extension LibraryModel {
    var macroSession: AuthenticatedSession? {
        guard case let .connected(session) = control.connectionState, control.phase == .connected,
              control.selected == session.deviceID else { return nil }
        return session
    }

    func navigateMacro(_ action: LocalNavigation) async throws {
        guard !busy, editingDeck == nil, let profile = currentProfile else { throw MacroRuntimeError.unavailable }
        guard macroDestinationExists(action, profile: profile) else { throw MacroRuntimeError.invalidAction }
        problem = nil
        await navigate(action)
        try Task.checkCancellation()
        guard problem == nil else { throw MacroRuntimeError.actionFailed }
    }

    private func macroDestinationExists(_ action: LocalNavigation, profile: ProfileSummary) -> Bool {
        switch action {
        case let .folder(id): profile.folders.contains { $0.id == id }
        case let .deck(id): profile.decks.contains { $0.id == id }
        case let .profile(id): profiles.contains { $0.id == id } && workspace.profiles[id]?.disabled != true
        case .home: rootDeck(for: profile) != nil
        case .back: true
        }
    }
}
