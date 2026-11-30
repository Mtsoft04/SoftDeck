import Foundation
@testable import SoftDeckCore
import SoftDeckModels
import Testing

private func noteInvocation() throws -> PluginInvocation {
    let key = try PluginKey("com.softdeck.notes")
    return PluginInvocation(
        reference: PluginActionReference(plugin: key, action: "note"), revision: 1, installationID: UUID(),
        action: .init(id: "note", name: "Note", operation: .showMessage, message: "Hello"),
        integration: nil, integrationRevision: nil
    )
}

@Test func pluginRuntimeCompletesTypedInvocation() async throws {
    let invocation = try noteInvocation()
    let result = try await PluginRuntime().execute(invocation) { request in
        #expect(request == invocation)
        return PluginActionResult(value: .string("Hello"))
    }
    #expect(result.status == .succeeded)
    #expect(result.value == .string("Hello"))
}

@Test func pluginRuntimeDeadlineCancelsWaitingOperation() async throws {
    let invocation = try noteInvocation()
    let signal = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let clock = MacroClock(now: { .zero }, sleep: { limit in
        #expect(limit == .seconds(10))
        var iterator = signal.stream.makeAsyncIterator()
        _ = await iterator.next()
    })
    let runtime = PluginRuntime(clock: clock)
    await #expect(throws: PluginFailure.timedOut) {
        try await runtime.execute(invocation) { _ in
            signal.continuation.yield(true)
            try await Task.sleep(for: .seconds(600))
            return PluginActionResult()
        }
    }
}
