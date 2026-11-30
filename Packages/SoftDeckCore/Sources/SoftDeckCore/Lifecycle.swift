import SoftDeckModels

public protocol ApplicationLifecycle: AnyObject {
    @MainActor func start()
    @MainActor func stop()
}

@MainActor
public final class AgentLifecycleCoordinator {
    private let lifecycle: any ApplicationLifecycle
    public private(set) var status: AgentStatus = .stopped

    public init(lifecycle: any ApplicationLifecycle) {
        self.lifecycle = lifecycle
    }

    public func start() {
        guard status == .stopped else { return }
        lifecycle.start()
        status = .running
    }

    public func stop() {
        guard status == .running else { return }
        lifecycle.stop()
        status = .stopped
    }
}
