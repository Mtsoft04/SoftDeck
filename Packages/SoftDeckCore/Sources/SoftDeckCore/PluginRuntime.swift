import SoftDeckModels

public struct PluginRuntime: Sendable {
    let clock: MacroClock

    public init(clock: MacroClock = .continuous) {
        self.clock = clock
    }

    public func execute(
        _ invocation: PluginInvocation,
        perform: @escaping @Sendable (PluginInvocation) async throws -> PluginActionResult
    ) async throws -> PluginActionResult {
        try await withThrowingTaskGroup(of: PluginActionResult.self) { group in
            group.addTask {
                try Task.checkCancellation()
                return try await perform(invocation)
            }
            group.addTask {
                try await clock.sleep(.seconds(10))
                try Task.checkCancellation()
                throw PluginFailure.timedOut
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw PluginFailure.cancelled }
            try Task.checkCancellation()
            return result
        }
    }
}
