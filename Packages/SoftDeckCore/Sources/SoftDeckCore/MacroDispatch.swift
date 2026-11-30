import Foundation
import SoftDeckModels

public struct MacroClock: Sendable {
    let now: @Sendable () -> Duration
    let sleep: @Sendable (Duration) async throws -> Void

    public init(now: @escaping @Sendable () -> Duration, sleep: @escaping @Sendable (Duration) async throws -> Void) {
        self.now = now
        self.sleep = sleep
    }

    public static var continuous: Self {
        let clock = ContinuousClock()
        let origin = clock.now
        return Self(now: { origin.duration(to: clock.now) }, sleep: { try await clock.sleep(for: $0) })
    }
}

public struct MacroDispatch: Sendable {
    let action: @Sendable (ActionBinding) async throws -> Void
    let integration: @Sendable (IntegrationID) async throws -> ConfigurationValue?
    let plugin: @Sendable (PluginActionReference) async throws -> ConfigurationValue?
    let connected: @Sendable () async -> Bool
    let notify: @Sendable (String) async -> Void

    public init(
        action: @escaping @Sendable (ActionBinding) async throws -> Void,
        connected: @escaping @Sendable () async -> Bool = { false },
        notify: @escaping @Sendable (String) async -> Void = { _ in },
        integration: @escaping @Sendable (IntegrationID) async throws -> ConfigurationValue? = { _ in
            throw MacroRuntimeError.denied
        },
        plugin: @escaping @Sendable (PluginActionReference) async throws -> ConfigurationValue? = { _ in
            throw MacroRuntimeError.denied
        }
    ) {
        self.action = action
        self.integration = integration
        self.plugin = plugin
        self.connected = connected
        self.notify = notify
    }
}
