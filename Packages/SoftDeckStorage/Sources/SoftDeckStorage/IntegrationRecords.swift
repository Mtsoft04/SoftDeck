import Foundation
import SoftDeckModels

struct IntegrationRecords: Codable, Sendable {
    var definitions: [IntegrationID: IntegrationDefinition] = [:]
    var runs: [IntegrationRun] = []
    var environments: [EnvironmentID: IntegrationEnvironment]?

    func validate() throws {
        guard definitions.count <= 100, runs.count <= 1000,
              definitions.allSatisfy({ $0.key == $0.value.id }), Set(runs.map(\.id)).count == runs.count,
              runs.allSatisfy(Self.isValidRun) else { throw IntegrationFailure.invalidConfiguration }
        let storedEnvironments = environments ?? [:]
        guard storedEnvironments.count <= 20, storedEnvironments.allSatisfy({ entry in
            entry.key == entry.value.id && !entry.value.name.isEmpty && entry.value.name.utf8.count <= 96
                && entry.value.origin.utf8.count <= 260
        }) else { throw IntegrationFailure.invalidConfiguration }
        for definition in definitions.values {
            try definition.validate()
        }
    }

    private static func isValidRun(_ run: IntegrationRun) -> Bool {
        let reserved = run.reservedOutputTokens.map { (1 ... 4096).contains($0) } ?? true
        let input = run.inputTokens.map { (0 ... 10_000_000).contains($0) } ?? true
        let output = run.outputTokens.map { (0 ... 10_000_000).contains($0) } ?? true
        return reserved && input && output
    }
}

public extension SwiftDataLibrary {
    func integrationEnvironments() throws -> [IntegrationEnvironment] {
        try (current().integrations.environments ?? [:]).values.sorted { $0.name < $1.name }
    }

    func saveIntegrationEnvironment(_ value: IntegrationEnvironment) throws {
        try commit { state in
            var entries = state.integrations.environments ?? [:]
            entries[value.id] = value
            state.integrations.environments = entries
        }
    }

    func deleteIntegrationEnvironment(_ id: EnvironmentID) throws {
        try commit { state in
            state.integrations.environments?[id] = nil
        }
    }

    func integrations() throws -> [IntegrationDefinition] {
        try current().integrations.definitions.values.sorted { ($0.name, $0.id.rawValue) < ($1.name, $1.id.rawValue) }
    }

    func saveIntegration(_ definition: IntegrationDefinition, expectedRevision: Int?) throws -> IntegrationDefinition {
        try commit { state in
            let existing = state.integrations.definitions[definition.id]
            guard existing?.revision == expectedRevision, (existing?.revision ?? 0) < Int.max else {
                throw RepositoryFailure.conflict
            }
            var updated = definition
            updated.revision = (existing?.revision ?? 0) + 1
            state.integrations.definitions[updated.id] = updated
            return updated
        }
    }

    func deleteIntegration(_ id: IntegrationID) throws {
        try commit { state in
            guard state.integrations.definitions.removeValue(forKey: id) != nil else {
                throw RepositoryFailure.notFound
            }
            for button in Array(state.records.buttonRecords.values) {
                let kept = button.bindings.filter { IntegrationID(binding: $0) != id }
                if kept != button.bindings {
                    let updated = try DeckButton(id: button.id, deckID: button.deckID, title: button.title,
                                                 position: button.position, appearance: button.appearance,
                                                 isEnabled: button.isEnabled, bindings: kept)
                    try state.records.updateButton(updated, replacing: button)
                }
            }
        }
    }

    func integrationRuns() throws -> [IntegrationRun] {
        try current().integrations.runs
    }

    func reserveIntegration(_ definition: IntegrationDefinition, date: Date = Date()) throws -> IntegrationRun {
        try commit { state in
            guard state.integrations.definitions[definition.id] == definition, definition.enabled else {
                throw IntegrationFailure.invalidConfiguration
            }
            var records = state.integrations.runs
            records.removeAll { $0.date < date - 30 * 86400 }
            let recent = records.filter { $0.date >= date - 86400 }
            let same = recent.filter { $0.integration == definition.id }
            let monthly = records.filter { $0.integration == definition.id }
            guard records.count < 1000, monthly.count < (definition.monthlyLimit ?? 300) else {
                throw IntegrationFailure.budgetExceeded
            }
            let withinInterval = same.first.map { date.timeIntervalSince($0.date) >= 2 } ?? true
            guard withinInterval else { throw IntegrationFailure.throttled }
            guard same.count < definition.dailyLimit, recent.count < 200 else {
                throw IntegrationFailure.budgetExceeded
            }
            var run = IntegrationRun(integration: definition.id, date: date)
            if definition.kind.isAI {
                let consumed = same.reduce(0) { $0 + ($1.reservedOutputTokens ?? 0) }
                let budget = definition.dailyOutputTokenBudget ?? 20480
                guard consumed + definition.tokenLimit <= budget else { throw IntegrationFailure.budgetExceeded }
                let last = recent.first { $0.provider == definition.kind }
                let canSend = last.map { date.timeIntervalSince($0.date) >= 1 } ?? true
                guard canSend else { throw IntegrationFailure.throttled }
                run.provider = definition.kind
                run.reservedOutputTokens = definition.tokenLimit
            }
            state.integrations.runs = [run] + records
            return run
        }
    }

    func finishIntegration(_ run: IntegrationRun) throws {
        try commit { state in
            guard let index = state.integrations.runs.firstIndex(where: { $0.id == run.id }),
                  state.integrations.runs[index].status == nil, state.integrations.runs[index].failure == nil,
                  state.integrations.runs[index].integration == run.integration,
                  state.integrations.runs[index].reservedOutputTokens == run.reservedOutputTokens,
                  state.integrations.runs[index].provider == run.provider
            else { throw RepositoryFailure.conflict }
            state.integrations.runs[index] = run
        }
    }

    func interruptIntegrationRuns() throws {
        guard try current().integrations.runs.contains(where: { $0.status == nil && $0.failure == nil }) else { return }
        try commit { state in
            for index in state.integrations.runs.indices {
                let run = state.integrations.runs[index]
                guard run.status == nil, run.failure == nil else { continue }
                state.integrations.runs[index].failure = .unknownOutcome
            }
        }
    }
}
