import Foundation
@testable import SoftDeckCore
import SoftDeckModels
import Testing

private func definition(
    _ steps: [MacroStep], timeout: Duration = .seconds(3), retry: RetryPolicy? = nil,
    failure: MacroFailurePolicy = .stopOnFailure
) throws -> MacroDefinition {
    try MacroDefinition(id: MacroID(), name: "Test workflow", steps: steps,
                        executionPolicy: ExecutionPolicy(timeout: TimeoutConfiguration(limit: timeout), retry: retry),
                        failurePolicy: failure)
}

private func compile(
    _ macro: MacroDefinition, access: MacroActionAccess = .local, children: [MacroDefinition] = []
) throws -> MacroExecutionPlan {
    try MacroExecutionPlan(root: macro.id, definitions: [macro] + children, classify: { _ in access })
}

private func record(_ macro: MacroDefinition) -> MacroRunRecord {
    MacroRunRecord(macroID: macro.id, revision: macro.metadata.revision)
}

private actor Effects {
    var messages: [String] = []
    var actions = 0

    func add(_ message: String) {
        messages.append(message)
    }

    func attempted() -> Int {
        actions += 1; return actions
    }
}

@Test func typedBranchAndBoundedLoopUseOnlySelectedSteps() async throws {
    let expression = MacroExpression.compare(.variable("loopIndex"), .lessThan, .value(.integer(2)))
    let macro = try definition([
        .setVariable(name: "ready", value: .boolean(true)),
        .branch(.compare(.variable("ready"), .equals, .value(.boolean(true))),
                then: [.repeatWhile(expression, limit: 5, steps: [.notify("loop")])], otherwise: [.notify("wrong")]),
        .stop,
        .notify("after stop"),
    ])
    let effects = Effects()
    let result = try await MacroRuntime().run(
        compile(macro), as: record(macro), dispatch: MacroDispatch(action: { _ in },
                                                                   notify: { await effects.add($0) })
    )
    #expect(result.status == .succeeded)
    #expect(await effects.messages == ["loop", "loop"])
    #expect(result.skipped == 1)
}

@Test func parallelVariablesStayIsolatedAndEffectsAreRejected() async throws {
    let macro = try definition([
        .parallelGroup([
            .setVariable(name: "branch", value: .integer(1)),
            .setVariable(name: "branch", value: .integer(2)),
        ]),
        .branch(.exists("branch"), then: [.notify("leak")], otherwise: [.notify("isolated")]),
    ])
    let effects = Effects()
    let dispatch = MacroDispatch(action: { _ in }, notify: { await effects.add($0) })
    let result = try await MacroRuntime().run(compile(macro), as: record(macro), dispatch: dispatch)
    #expect(result.status == .succeeded)
    #expect(await effects.messages == ["isolated"])

    let action = try LocalNavigation.home.binding(order: 0)
    let unsafe = try definition([.parallelGroup([.executeAction(action), .delay(.milliseconds(1))])])
    #expect(throws: MacroRuntimeError.invalidParallelAction) { try compile(unsafe) }
}

@Test func nestedPlanCapturesExactDefinitionAndSimulationDoesNotDispatch() async throws {
    let action = try LocalNavigation.home.binding(order: 0)
    let child = try definition([.executeAction(action), .notify("private")])
    let root = try definition([.runMacro(child.id)])
    let plan = try compile(root, children: [child])
    let effects = Effects()
    let dispatch = MacroDispatch(action: { _ in _ = await effects.attempted() },
                                 notify: { await effects.add($0) })
    let result = await MacroRuntime().run(plan, as: record(root), dispatch: dispatch, simulation: true)
    #expect(plan.definitions[child.id] == child)
    #expect(result.status == .succeeded)
    #expect(result.completed == 3)
    #expect(await effects.actions == 0)
    #expect(await effects.messages.isEmpty)
}

@Test func readOnlyRetriesAreBoundedAndPermissionDenialDoesNotContinue() async throws {
    let action = try LocalNavigation.home.binding(order: 0)
    let retry = try RetryPolicy(maximumRetries: 1, initialDelayMilliseconds: 1, maximumDelayMilliseconds: 1)
    let macro = try definition([.executeAction(action), .notify("after")], retry: retry,
                               failure: .continueOnFailure)
    let read = Effects()
    let signalClock = MacroClock(now: { .zero }, sleep: { duration in
        if duration != .milliseconds(1) {
            try await Task.sleep(for: .seconds(600))
        }
    })
    let admitted = MacroDispatch(action: { _ in
        if await read.attempted() == 1 {
            throw MacroRuntimeError.retryableRead
        }
    }, notify: { await read.add($0) })
    let success = try await MacroRuntime(clock: signalClock).run(
        compile(macro, access: .retryableRead), as: record(macro), dispatch: admitted
    )
    #expect(success.status == .succeeded)
    #expect(await read.actions == 2)

    let denied = Effects()
    let unauthorized = MacroDispatch(action: { _ in
        _ = await denied.attempted()
        throw MacroRuntimeError.denied
    }, notify: { await denied.add($0) })
    let rejected = try await MacroRuntime().run(compile(macro, access: .remote), as: record(macro),
                                                dispatch: unauthorized)
    #expect(rejected.status == .failed)
    #expect(await denied.actions == 1)
    #expect(await denied.messages.isEmpty)
}

@Test func cancelledRemoteDispatchReportsAnUnknownOutcome() async throws {
    let action = try LocalNavigation.home.binding(order: 0)
    let macro = try definition([.executeAction(action)])
    let plan = try compile(macro, access: .remote)
    let started = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let run = Task {
        await MacroRuntime().run(plan, as: record(macro), dispatch: MacroDispatch(action: { _ in
            started.continuation.yield(true)
            try await Task.sleep(for: .seconds(600))
        }))
    }
    var iterator = started.stream.makeAsyncIterator()
    _ = await iterator.next()
    run.cancel()
    #expect(await run.value.status == .unknownOutcome)
}

@Test func deadlineCanInterruptAWaitingWorkflow() async throws {
    let macro = try definition([.delay(.milliseconds(100))], timeout: .seconds(1))
    let deadline = MacroClock(now: { .zero }, sleep: { duration in
        if duration != .seconds(1) {
            try await Task.sleep(for: .seconds(600))
        }
    })
    let result = try await MacroRuntime(clock: deadline).run(
        compile(macro), as: record(macro), dispatch: MacroDispatch(action: { _ in })
    )
    #expect(result.status == .timedOut)
}

@Test func interchangeRedactsTextAndDoesNotEnableImports() throws {
    let macro = try definition([
        .setVariable(name: "token", value: .string("private-token")),
        .notify("private-message"),
    ])
    let file = try MacroInterchange.export(macro, allows: { _ in false })
    let bytes = try #require(String(bytes: file, encoding: .utf8))
    #expect(!bytes.contains("private-token"))
    #expect(!bytes.contains("private-message"))
    let imported = try MacroInterchange.preview(file, allows: { _ in false })
    #expect(imported.id != macro.id)
    #expect(!imported.metadata.enabled)
    let action = try LocalNavigation.home.binding(order: 0)
    let nonportable = try definition([.executeAction(action)])
    #expect(throws: MacroRuntimeError.invalidAction) {
        try MacroInterchange.export(nonportable, allows: { _ in false })
    }
}

@Test func expressionTypeAndDepthValidationAreBounded() throws {
    let invalid = MacroExpression.compare(.value(.integer(1)), .equals, .value(.string("1")))
    #expect(throws: MacroRuntimeError.invalidVariable) {
        try invalid.evaluate(in: MacroVariables(values: [:]), connected: false)
    }
    var deeplyNested = MacroExpression.connected
    for _ in 0 ..< 8 {
        deeplyNested = .not(deeplyNested)
    }
    #expect(throws: DomainError.invalidMacro) { try deeplyNested.validate() }
}

@Test func compilationRejectsRecursiveAndOverBudgetNestedMacros() throws {
    let firstID = MacroID()
    let secondID = MacroID()
    let timeout = try ExecutionPolicy(timeout: TimeoutConfiguration(limit: .seconds(3)))
    let first = try MacroDefinition(id: firstID, name: "First", steps: [.runMacro(secondID)],
                                    executionPolicy: timeout, failurePolicy: .stopOnFailure)
    let second = try MacroDefinition(id: secondID, name: "Second", steps: [.runMacro(firstID)],
                                     executionPolicy: timeout, failurePolicy: .stopOnFailure)
    #expect(throws: DomainError.recursiveMacro) { try compile(first, children: [second]) }

    let child = try definition([.repeatSteps(count: 100, steps: [.stop])])
    let root = try definition([.repeatSteps(count: 3, steps: [.runMacro(child.id)])])
    #expect(throws: DomainError.invalidMacro) { try compile(root, children: [child]) }
}

@Test func importRejectsOversizedAndUnsupportedWorkflows() throws {
    let oversized = Data(repeating: 0x20, count: MacroInterchange.byteLimit + 1)
    #expect(throws: DomainError.invalidMacro) {
        try MacroInterchange.preview(oversized, allows: { _ in true })
    }

    let action = try LocalNavigation.home.binding(order: 0)
    let macro = try definition([.executeAction(action)])
    let exported = try MacroInterchange.export(macro, allows: { _ in true })
    #expect(throws: MacroRuntimeError.invalidAction) {
        try MacroInterchange.preview(exported, allows: { _ in false })
    }
}

@Test func measuresPureMacroExecution() async throws {
    let macro = try definition([.repeatSteps(count: 10, steps: [.setVariable(name: "count", value: .integer(1))])])
    let plan = try compile(macro)
    let dispatch = MacroDispatch(action: { _ in })
    let clock = ContinuousClock()
    let start = clock.now
    for _ in 0 ..< 50 {
        let result = await MacroRuntime().run(plan, as: record(macro), dispatch: dispatch, simulation: true)
        #expect(result.completed == 11)
    }
    print("Macro runtime benchmark: 50 executions / 11 counted steps, \(start.duration(to: clock.now))")
}

@Test func macroUsesTypedIntegrationResultAndDryRunNeverDispatchesIt() async throws {
    let service = IntegrationID()
    let step = try MacroStep.executeAction(service.binding(order: 0, output: "ready"))
    let whenReady = MacroExpression.compare(.variable("ready"), .equals, .value(.boolean(true)))
    let macro = try definition([step, .branch(whenReady, then: [.notify("ready")], otherwise: [.stop])])
    let effects = Effects()
    let dispatch = MacroDispatch(action: { _ in Issue.record("Used the wrong dispatcher") }, notify: {
        await effects.add($0)
    }, integration: { id in
        #expect(id == service)
        _ = await effects.attempted()
        return .boolean(true)
    })
    let plan = try compile(macro)
    #expect(plan.integrationIDs == [service])
    let live = await MacroRuntime().run(plan, as: record(macro), dispatch: dispatch)
    _ = await MacroRuntime().run(plan, as: record(macro), dispatch: dispatch, simulation: true)
    #expect(live.status == .succeeded)
    #expect(await effects.messages == ["ready"])
    #expect(await effects.actions == 1)
}

@Test func macroDispatchesPluginScalarAndDryRunDoesNotCallIt() async throws {
    let item = try PluginActionReference(plugin: PluginKey("com.example.counter"), action: "read")
    let binding = try item.binding(order: 0, output: "count")
    let matched = MacroExpression.compare(.variable("count"), .equals, .value(.integer(4)))
    let steps: [MacroStep] = [.executeAction(binding), .branch(matched, then: [.notify("ready")], otherwise: [.stop])]
    let macro = try definition(steps)
    let plan = try compile(macro)
    let effects = Effects()
    let dispatch = MacroDispatch(action: { _ in Issue.record("Unexpected dispatch") }, notify: {
        await effects.add($0)
    }, plugin: { reference in
        #expect(reference == item)
        _ = await effects.attempted()
        return .integer(4)
    })
    let runtime = MacroRuntime()
    let result = await runtime.run(plan, as: record(macro), dispatch: dispatch)
    _ = await runtime.run(plan, as: record(macro), dispatch: dispatch, simulation: true)
    #expect(plan.pluginActions == [item])
    #expect(result.status == .succeeded)
    #expect(await effects.actions == 1)
    #expect(await effects.messages == ["ready"])
}
