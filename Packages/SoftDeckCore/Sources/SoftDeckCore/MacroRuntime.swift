import Foundation
import SoftDeckModels

public struct MacroProgress: Sendable {
    public let run: MacroRunRecord
    public let step: MacroStepID?

    public init(run: MacroRunRecord, step: MacroStepID? = nil) {
        self.run = run
        self.step = step
    }
}

public struct MacroRuntime: Sendable {
    public let clock: MacroClock

    public init(clock: MacroClock = .continuous) {
        self.clock = clock
    }

    public func run(
        _ plan: MacroExecutionPlan, as record: MacroRunRecord, dispatch: MacroDispatch,
        simulation: Bool = false, progress: @escaping @Sendable (MacroProgress) async -> Void = { _ in }
    ) async -> MacroRunRecord {
        let tracker = MacroTracker(record, progress: progress)
        let deadline = clock.now() + plan.root.executionPolicy.timeout.limit
        let execution = MacroExecution(plan: plan, dispatch: dispatch, simulation: simulation,
                                       clock: clock, deadline: deadline, tracker: tracker)
        await tracker.publish(status: .running)
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { try await execution.execute(plan.root, depth: 1, deadline: deadline) }
                group.addTask {
                    try await clock.sleep(max(.zero, deadline - clock.now()))
                    try Task.checkCancellation()
                    throw MacroRuntimeError.timeout
                }
                defer { group.cancelAll() }
                _ = try await group.next()
            }
            return await tracker.finish(tracker.outcome)
        } catch is CancellationError {
            return await tracker.finish(.cancelled)
        } catch MacroRuntimeError.timeout {
            return await tracker.finish(.timedOut)
        } catch MacroRuntimeError.interrupted {
            return await tracker.finish(.interrupted)
        } catch MacroRuntimeError.unknownOutcome {
            return await tracker.finish(.unknownOutcome)
        } catch {
            return await tracker.finish(.failed)
        }
    }
}

private struct MacroExecution: Sendable {
    let plan: MacroExecutionPlan
    let dispatch: MacroDispatch
    let simulation: Bool
    let clock: MacroClock
    let deadline: Duration
    let tracker: MacroTracker

    private struct Scope: Sendable {
        let definition: MacroDefinition
        let depth: Int
        var variables: MacroVariables
    }

    func execute(_ definition: MacroDefinition, depth: Int, deadline: Duration) async throws {
        guard depth <= MacroDefinition.maximumCallDepth else { throw MacroRuntimeError.budgetExceeded }
        let variables = MacroVariables(values: definition.variables.values)
        let limit = min(deadline, clock.now() + definition.executionPolicy.timeout.limit)
        let child = Self(plan: plan, dispatch: dispatch, simulation: simulation, clock: clock,
                         deadline: limit, tracker: tracker)
        var scope = Scope(definition: definition, depth: depth, variables: variables)
        _ = try await child.series(definition.steps, scope: &scope)
    }

    private func check() throws {
        try Task.checkCancellation()
        guard clock.now() < deadline else { throw MacroRuntimeError.timeout }
    }

    private func series(_ steps: [MacroStep], scope: inout Scope) async throws -> Bool {
        for step in steps where try await visit(step, scope: &scope) {
            return true
        }
        return false
    }

    private func visit(_ step: MacroStep, scope: inout Scope) async throws -> Bool {
        try check()
        let item = step.unwrapped
        try await tracker.admit()
        if !item.enabled {
            await tracker.count(.skipped, step: item.id)
            return false
        }
        await tracker.publish(status: .running, step: item.id)
        do {
            let stop = try await perform(item.body, scope: &scope)
            scope.variables.previous = true
            await tracker.count(.completed, step: item.id)
            return stop
        } catch let error as MacroRuntimeError {
            scope.variables.previous = false
            await tracker.count(.failed, step: item.id)
            let recoverable: [MacroRuntimeError] = [.actionFailed, .waitExpired, .invalidVariable]
            if scope.definition.failurePolicy == .continueOnFailure, recoverable.contains(error) {
                return false
            }
            throw error
        }
    }

    private func perform(_ step: MacroStep, scope: inout Scope) async throws -> Bool {
        switch step {
        case let .executeAction(binding):
            try await runAction(binding, scope: &scope)
        case let .delay(duration):
            if !simulation {
                try await pause(duration, cutoff: deadline)
            }
        case let .setVariable(name, value):
            try scope.variables.set(name, to: value)
        case let .waitUntil(expression, milliseconds, polling):
            try await wait(expression, milliseconds: milliseconds, polling: polling, variables: scope.variables)
        case let .notify(message):
            if !simulation {
                await dispatch.notify(message)
            }
        case .stop: return true
        default: return try await performFlow(step, scope: &scope)
        }
        return false
    }

    private func performFlow(_ step: MacroStep, scope: inout Scope) async throws -> Bool {
        switch step {
        case let .conditional(condition, success, fallback):
            let expression = MacroExpression.compare(.variable(condition.key), .equals, .value(condition.equals))
            return try await branch(expression, success, fallback, scope: &scope)
        case let .branch(expression, success, fallback):
            return try await branch(expression, success, fallback, scope: &scope)
        case let .repeatSteps(count, steps):
            return try await loop(count, steps, nil, scope: &scope)
        case let .repeatWhile(expression, limit, steps):
            return try await loop(limit, steps, expression, scope: &scope)
        case let .parallelGroup(steps):
            try await parallel(steps, scope: scope)
        case let .runMacro(id):
            guard let child = plan.definitions[id] else { throw MacroRuntimeError.unavailable }
            try await execute(child, depth: scope.depth + 1, deadline: deadline)
        default: throw MacroRuntimeError.invalidAction
        }
        return false
    }

    private func evaluate(_ expression: MacroExpression, variables: MacroVariables) async throws -> Bool {
        let connected = simulation ? false : await dispatch.connected()
        return try expression.evaluate(in: variables, connected: connected)
    }

    private func branch(
        _ expression: MacroExpression, _ success: [MacroStep], _ fallback: [MacroStep], scope: inout Scope
    ) async throws -> Bool {
        let matched = try await evaluate(expression, variables: scope.variables)
        await tracker.skip(matched ? fallback.count : success.count)
        return try await series(matched ? success : fallback, scope: &scope)
    }

    private func loop(
        _ count: Int, _ steps: [MacroStep], _ condition: MacroExpression?, scope: inout Scope
    ) async throws -> Bool {
        let previous = scope.variables.values["loopIndex"]
        defer { scope.variables.restoreLoopIndex(previous) }
        for index in 0 ..< count {
            try check()
            scope.variables.restoreLoopIndex(.integer(Int64(index)))
            if let condition, try await !evaluate(condition, variables: scope.variables) {
                break
            }
            if try await series(steps, scope: &scope) {
                return true
            }
        }
        return false
    }

    private func parallel(_ steps: [MacroStep], scope: Scope) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for step in steps {
                group.addTask {
                    var local = scope
                    _ = try await visit(step, scope: &local)
                }
            }
            while try await group.next() != nil {}
        }
    }

    private func wait(
        _ expression: MacroExpression, milliseconds: Int, polling: Int, variables: MacroVariables
    ) async throws {
        let end = min(deadline, clock.now() + .milliseconds(milliseconds))
        while true {
            try check()
            if try await evaluate(expression, variables: variables) {
                return
            }
            if simulation || clock.now() >= end {
                throw MacroRuntimeError.waitExpired
            }
            try await pause(.milliseconds(polling), cutoff: end)
        }
    }

    private func pause(_ duration: Duration, cutoff: Duration) async throws {
        try check()
        await tracker.publish(status: .waiting)
        try await clock.sleep(min(duration, max(.zero, cutoff - clock.now())))
        try check()
    }

    private func runAction(_ binding: ActionBinding, scope: inout Scope) async throws {
        let value = try await action(binding, retry: scope.definition.executionPolicy.retry)
        let key = outputVariable(binding)
        if !simulation, let key {
            guard let value, (try? ActionConfiguration([key: value])) != nil else {
                throw MacroRuntimeError.invalidVariable
            }
            try scope.variables.set(key, to: value)
        }
    }

    private func outputVariable(_ binding: ActionBinding) -> String? {
        if PluginActionReference(binding: binding) != nil {
            return PluginActionReference.outputVariable(for: binding)
        }
        if IntegrationID(binding: binding) != nil {
            return IntegrationID.outputVariable(for: binding)
        }
        return nil
    }

    private func action(_ binding: ActionBinding, retry: RetryPolicy?) async throws -> ConfigurationValue? {
        guard let access = plan.access[binding.id] else { throw MacroRuntimeError.invalidAction }
        guard !simulation else { return nil }
        var retries = 0
        while true {
            try check()
            do {
                return try await dispatchUntilDeadline(binding, access: access)
            } catch MacroRuntimeError.retryableRead where access == .retryableRead {
                retries += 1
                guard let delay = retry?.delay(forRetry: retries) else { throw MacroRuntimeError.actionFailed }
                try await tracker.admit()
                try await pause(delay, cutoff: deadline)
            }
        }
    }

    private func dispatchUntilDeadline(
        _ binding: ActionBinding, access: MacroActionAccess
    ) async throws -> ConfigurationValue? {
        try await withThrowingTaskGroup(of: ConfigurationValue?.self) { group in
            group.addTask {
                do {
                    if let id = IntegrationID(binding: binding) {
                        return try await dispatch.integration(id)
                    }
                    if let reference = PluginActionReference(binding: binding) {
                        return try await dispatch.plugin(reference)
                    }
                    try await dispatch.action(binding)
                    return nil
                } catch is CancellationError {
                    if access != .local {
                        await tracker.markUncertain()
                    }
                    throw CancellationError()
                } catch MacroRuntimeError.unknownOutcome {
                    await tracker.markUncertain()
                    throw MacroRuntimeError.unknownOutcome
                }
            }
            group.addTask {
                try await clock.sleep(max(.zero, deadline - clock.now()))
                try Task.checkCancellation()
                throw MacroRuntimeError.timeout
            }
            defer { group.cancelAll() }
            return try await group.next() ?? nil
        }
    }
}

private struct MacroNode {
    let id: MacroStepID?
    let enabled: Bool
    let body: MacroStep
}

private extension MacroStep {
    var unwrapped: MacroNode {
        if case let .identified(id, enabled, step) = self {
            return MacroNode(id: id, enabled: enabled, body: step)
        }
        return MacroNode(id: nil, enabled: true, body: self)
    }
}

private actor MacroTracker {
    enum Count { case completed, failed, skipped }

    private var record: MacroRunRecord
    private var remaining = MacroDefinition.maximumStepCount
    private var uncertain = false
    let progress: @Sendable (MacroProgress) async -> Void

    init(_ record: MacroRunRecord, progress: @escaping @Sendable (MacroProgress) async -> Void) {
        self.record = record
        self.progress = progress
    }

    var outcome: MacroRunStatus {
        guard record.failed > 0 else { return .succeeded }
        return record.completed > 0 ? .partialSuccess : .failed
    }

    func admit() throws {
        guard remaining > 0 else { throw MacroRuntimeError.budgetExceeded }
        remaining -= 1
    }

    func markUncertain() {
        uncertain = true
    }

    func publish(status: MacroRunStatus, step: MacroStepID? = nil) async {
        record.status = status
        record.sequence += 1
        await progress(MacroProgress(run: record, step: step))
    }

    func count(_ kind: Count, step: MacroStepID?) async {
        switch kind {
        case .completed: record.completed += 1
        case .failed: record.failed += 1
        case .skipped: record.skipped += 1
        }
        await publish(status: .running, step: step)
    }

    func skip(_ count: Int) {
        record.skipped += count
    }

    func finish(_ status: MacroRunStatus) async -> MacroRunRecord {
        record.finishedAt = max(Date(), record.startedAt)
        await publish(status: uncertain ? .unknownOutcome : status)
        return record
    }
}
