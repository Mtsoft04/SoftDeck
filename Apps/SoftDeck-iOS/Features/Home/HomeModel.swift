import Observation
import SoftDeckCore
import SoftDeckModels

@MainActor
@Observable
final class HomeModel {
    let configuration: AppConfiguration
    var sessionState: SessionState {
        controlSession ?? localSession
    }

    private var localSession: SessionState = .disconnected
    private var controlSession: SessionState?
    private let connection: ConnectionCoordinator

    var connectionStatus: ConnectionStatus {
        switch sessionState {
        case .connected: .connected
        case .discovering, .connecting, .authenticating, .reconnecting: .connecting
        case .disconnected, .disconnecting, .failed: .disconnected
        }
    }

    init(configuration: AppConfiguration, connection: ConnectionCoordinator) {
        self.configuration = configuration
        self.connection = connection
    }

    func setControlSession(_ state: SessionState) {
        controlSession = state == .disconnected ? nil : state
    }

    func observeConnectionStatus(events: EventBus) async {
        let subscription = await events.subscribe()
        defer { subscription.cancel() }
        await refreshConnectionStatus()
        for await record in subscription.stream {
            if case .connectionStateChanged = record.event {
                await refreshConnectionStatus()
            }
        }
    }

    func refreshConnectionStatus() async {
        let state = await connection.state
        guard !Task.isCancelled else { return }
        localSession = state
    }
}
