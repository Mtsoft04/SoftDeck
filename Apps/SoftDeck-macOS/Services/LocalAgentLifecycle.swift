import Observation

enum AgentServiceHealth: String, Equatable {
    case idle = "Not checked"
    case healthy = "Healthy"
    case warning = "Warning"
    case failed = "Failed"
    case unavailable = "Unavailable"
}

enum AgentLifecycleState: String {
    case stopped = "Stopped"
    case starting = "Starting"
    case running = "Running"
    case restarting = "Restarting"
    case stopping = "Stopping"
    case degraded = "Degraded"
    case failed = "Failed"

    var isTransitioning: Bool {
        self == .starting || self == .restarting || self == .stopping
    }

    var isRunning: Bool {
        self == .running || self == .degraded
    }
}

@MainActor
protocol AgentService: AnyObject {
    var health: AgentServiceHealth { get }
    func initialize() async throws
    func start() async throws
    func stop()
}

@MainActor
@Observable
final class AgentLifecycle {
    struct Entry {
        let service: any AgentService
        let required: Bool
    }

    private let services: [Entry]
    private var started: [any AgentService] = []
    private var generation = 0
    private(set) var state: AgentLifecycleState = .stopped

    init(services: [Entry]) {
        self.services = services
    }

    func start() async {
        guard !state.isTransitioning, !state.isRunning else { return }
        state = .starting
        await bringUp()
    }

    func stop() {
        guard state != .stopped, !state.isTransitioning else { return }
        shutdown()
    }

    func restart() async {
        guard !state.isTransitioning else { return }
        state = .restarting
        tearDown()
        await bringUp()
    }

    func shutdown() {
        generation += 1
        state = .stopping
        tearDown()
        state = .stopped
    }

    private func bringUp() async {
        generation += 1
        let attempt = generation
        var degraded = false
        for entry in services {
            let service = entry.service
            do {
                started.append(service)
                try await service.initialize()
                guard attempt == generation else { return }
                try Task.checkCancellation()
                try await service.start()
                guard attempt == generation else { return }
                try Task.checkCancellation()
                degraded = degraded || service.health == .warning
            } catch {
                guard attempt == generation else { return }
                if error is CancellationError || entry.required {
                    tearDown()
                    state = error is CancellationError ? .stopped : .failed
                    return
                }
                started.removeLast().stop()
                degraded = true
            }
        }
        state = degraded ? .degraded : .running
    }

    private func tearDown() {
        for service in started.reversed() {
            service.stop()
        }
        started.removeAll()
    }
}
