import AppKit
import Observation
import SoftDeckActions
import SoftDeckModels
import SoftDeckNetworking

enum LocalApplicationAction: String, CaseIterable, Identifiable, Sendable {
    case launch = "Launch locally"
    case activate = "Activate locally"
    case hide = "Hide locally"
    case unhide = "Unhide locally"
    case quit = "Request quit locally"

    var id: Self {
        self
    }

    var typeID: ActionTypeID? {
        let name = switch self {
        case .launch: "launch"
        case .activate: "activate"
        case .hide: "hide"
        case .unhide: "unhide"
        case .quit: "quit"
        }
        return ActionTypeID(rawValue: "softdeck.application.\(name)")
    }
}

@MainActor
protocol LocalApplicationExecuting: Sendable {
    func execute(_ action: LocalApplicationAction, application: DesktopApplication) async throws
}

@MainActor
struct WorkspaceApplicationExecutor: LocalApplicationExecuting {
    func execute(_ action: LocalApplicationAction, application: DesktopApplication) async throws {
        try Task.checkCancellation()
        guard let bundleID = application.bundleIdentifier, bundleID != Bundle.main.bundleIdentifier,
              application.url == application.url.resolvingSymlinksInPath().standardizedFileURL,
              let bundle = Bundle(url: application.url), bundle.bundleIdentifier == bundleID,
              bundle.infoDictionary?["CFBundlePackageType"] as? String == "APPL"
        else {
            throw LocalActionFailure.unavailable
        }

        if action == .launch {
            let options = NSWorkspace.OpenConfiguration()
            options.activates = false
            options.allowsRunningApplicationSubstitution = false
            options.addsToRecentItems = false
            let launched = try await NSWorkspace.shared.openApplication(at: application.url, configuration: options)
            guard launched.bundleIdentifier == bundleID, !launched.isTerminated else {
                throw LocalActionFailure.rejected
            }
            return
        }

        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard let target = running.first(where: {
            !$0.isTerminated && $0.bundleURL?.standardizedFileURL == application.url
        }) else { throw LocalActionFailure.unavailable }
        try Task.checkCancellation()

        let accepted = switch action {
        case .activate: target.isActive || target.activate()
        case .hide: target.isHidden || target.hide()
        case .unhide: !target.isHidden || target.unhide()
        case .quit: target.terminate()
        case .launch: false
        }
        guard accepted else { throw LocalActionFailure.rejected }
    }
}

@MainActor
@Observable
final class LocalAgentActions {
    private let executor: any LocalApplicationExecuting
    private static let historyKey = "softdeck.agent.action-history.v1"
    private let defaults: UserDefaults
    private let dispatcher: LocalActionDispatcher
    private var task: Task<Void, Never>?
    private var switching: Task<Void, Never>?
    private var transition = UUID()
    private(set) var stopped = false
    private(set) var busy = false
    private(set) var history: [LocalActionRecord] = []
    private(set) var audioObservation: LocalAudioObservation?

    init(defaults: UserDefaults, executor: any LocalApplicationExecuting = WorkspaceApplicationExecutor()) {
        self.executor = executor
        self.defaults = defaults
        let stored = Self.loadHistory(defaults)
        history = stored
        dispatcher = LocalActionDispatcher(history: stored)
    }

    private static func loadHistory(_ defaults: UserDefaults) -> [LocalActionRecord] {
        guard let data = defaults.data(forKey: historyKey), data.count <= 16384,
              let records = try? JSONDecoder().decode([LocalActionRecord].self, from: data) else { return [] }
        return Array(records.prefix(64))
    }

    func perform(_ action: LocalApplicationAction, selected: DesktopApplication, on state: AgentState) {
        guard state.status.isRunning, !stopped, switching == nil, !busy, let type = action.typeID else { return }
        start(type) { [weak state, executor] in
            guard let state else { throw LocalActionFailure.stopped }
            let application = try await state.resolveLocalActionTarget(selected)
            try Task.checkCancellation()
            try await executor.execute(action, application: application)
        }
    }

    func performAudio(_ action: LocalAudioAction, percentage: Int, on state: AgentState) {
        guard state.status.isRunning, !stopped, switching == nil, !busy, let type = action.typeID else { return }
        start(type) { [weak state] in
            guard let state else { throw LocalActionFailure.stopped }
            try await state.executeLocalAudio(action, percentage: percentage)
        }
    }

    func performRemoteAudio(
        _ action: ControlAudioAction, context: ControlServer.AudioSession, on state: AgentState
    ) async throws {
        guard state.status.isRunning, state.control.permitsAudio(context.session), !stopped, switching == nil
        else { throw ControlFailure.unauthorized }
        guard !busy else { throw ControlFailure.queueFull }
        let command = action.localAction
        guard let type = command.typeID else { throw ControlFailure.methodNotSupported }
        busy = true
        defer { busy = false }
        do {
            try await dispatcher.run(RequestID(), action: type) { [weak state] in
                try await context.checkTrust()
                guard let state else { throw ControlFailure.unauthorized }
                try await state.executeAuthorizedAudio(command, session: context.session)
            }
        } catch {
            await recordHistory(dispatcher.history)
            try Task.checkCancellation()
            if error is CancellationError {
                throw CancellationError()
            }
            if error as? LocalActionFailure == .unavailable {
                throw ControlFailure.audioUnavailable
            }
            guard state.control.permitsAudio(context.session), !stopped else { throw ControlFailure.unauthorized }
            throw ControlFailure.internalError
        }
        await recordHistory(dispatcher.history)
    }

    func performRemoteResource(
        _ binding: ResourceBinding, context: ControlServer.AudioSession, on state: AgentState
    ) async throws {
        guard state.status.isRunning, state.control.permitsResources(context.session), !stopped, switching == nil,
              state.identity?.device.id == binding.agentID else { throw ControlFailure.unauthorized }
        guard !busy else { throw ControlFailure.queueFull }
        busy = true
        defer { busy = false }
        do {
            try await dispatcher.run(RequestID(), action: ResourceBinding.actionType, preserveOperationError: true) { [weak state] in
                try await context.checkTrust()
                guard let state else { throw ControlFailure.unauthorized }
                try await state.executeAuthorizedResource(binding, session: context.session)
            }
        } catch {
            await recordHistory(dispatcher.history)
            try Task.checkCancellation()
            if let failure = error as? ControlFailure { throw failure }
            if error as? LocalActionFailure == .timedOut { throw ControlFailure.requestTimeout }
            throw ControlFailure.internalError
        }
        await recordHistory(dispatcher.history)
    }

    fileprivate func runAudio(_ action: LocalAudioAction, percentage: Int) throws {
        audioObservation = nil
        audioObservation = try LocalAudioExecutor().execute(action, percentage: percentage)
    }

    private func start(_ type: ActionTypeID, operation: @escaping LocalActionDispatcher.Operation) {
        busy = true
        task = Task { [weak self, dispatcher] in
            _ = try? await dispatcher.run(RequestID(), action: type, operation: operation)
            let history = await dispatcher.history
            self?.recordHistory(history)
            self?.busy = false
            self?.task = nil
        }
    }

    private func recordHistory(_ history: [LocalActionRecord]) {
        self.history = history
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Self.historyKey)
        }
    }

    func clearHistory() async {
        guard !busy else { return }
        busy = true
        await dispatcher.clearHistory()
        history = []
        defaults.removeObject(forKey: Self.historyKey)
        busy = false
    }

    func stop() {
        stopped = true
        transition = UUID()
        task?.cancel()
        let previous = switching
        switching = Task { [dispatcher] in
            await previous?.value
            await dispatcher.stop()
        }
    }

    func resume() async {
        guard stopped, !busy else { return }
        let token = UUID()
        transition = token
        let previous = switching
        let operation = Task { [dispatcher] in
            await previous?.value
            guard !Task.isCancelled else { return }
            await dispatcher.resume()
        }
        switching = operation
        await operation.value
        guard transition == token, !operation.isCancelled else { return }
        switching = nil
        stopped = false
    }
}

private extension AgentState {
    func executeAuthorizedResource(_ binding: ResourceBinding, session: AuthenticatedSession) async throws {
        try Task.checkCancellation()
        guard status.isRunning, !localActions.stopped, control.permitsResources(session),
              identity?.device.id == binding.agentID else { throw ControlFailure.unauthorized }
        try await desktopResources.run(binding)
    }

    func executeAuthorizedAudio(_ action: LocalAudioAction, session: AuthenticatedSession) throws {
        try Task.checkCancellation()
        guard control.permitsAudio(session) else { throw ControlFailure.unauthorized }
        try executeLocalAudio(action, percentage: 0)
    }

    func executeLocalAudio(_ action: LocalAudioAction, percentage: Int) throws {
        guard status.isRunning, !localActions.stopped else { throw LocalActionFailure.stopped }
        try localActions.runAudio(action, percentage: percentage)
    }

    func resolveLocalActionTarget(_ selected: DesktopApplication) throws -> DesktopApplication {
        guard status.isRunning, !localActions.stopped,
              let app = registry.catalog.applications.first(where: { $0.id == selected.id }),
              app.bundleIdentifier == selected.bundleIdentifier else { throw LocalActionFailure.unavailable }
        return app
    }
}

private extension ControlAudioAction {
    var localAction: LocalAudioAction {
        switch self {
        case .volumeUp: .raise
        case .volumeDown: .down
        case .mute: .mute
        case .unmute: .unmute
        }
    }
}
