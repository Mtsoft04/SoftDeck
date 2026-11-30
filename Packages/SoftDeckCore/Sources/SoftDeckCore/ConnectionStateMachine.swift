import SoftDeckModels

enum ConnectionTransition: Sendable {
    case discover, connect, transportOpened, authenticated(AuthenticatedSession)
    case retry, disconnect, closed, fail(ConnectionFailure)
}

struct ConnectionStateMachine {
    private(set) var state: SessionState = .disconnected

    mutating func apply(_ event: ConnectionTransition) throws {
        switch (state, event) {
        case (.disconnected, .discover), (.failed, .discover):
            state = .discovering
        case (.disconnected, .connect), (.discovering, .connect), (.reconnecting, .connect), (.failed, .connect):
            state = .connecting
        case (.connecting, .transportOpened):
            state = .authenticating
        case let (.authenticating, .authenticated(session)):
            state = .connected(session)
        case (.connected, .retry), (.connecting, .retry), (.authenticating, .retry):
            state = .reconnecting
        case (.discovering, .disconnect), (.connecting, .disconnect), (.authenticating, .disconnect),
             (.connected, .disconnect), (.reconnecting, .disconnect), (.failed, .disconnect):
            state = .disconnecting
        case (.disconnecting, .closed):
            state = .disconnected
        case let (.connecting, .fail(failure)), let (.authenticating, .fail(failure)),
             let (.reconnecting, .fail(failure)):
            state = .failed(failure)
        default:
            throw ConnectionFailure.invalidTransition
        }
    }
}
