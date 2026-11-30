import Foundation
import SoftDeckModels

struct MacroRecords: Codable, Sendable {
    static let historyLimit = 1000
    static let retention: TimeInterval = 30 * 24 * 60 * 60
    var definitions: [MacroID: MacroDefinition] = [:]
    var history: [MacroRunRecord] = []

    func validate() throws {
        guard definitions.count <= MacroDefinition.maximumDefinitions,
              definitions.allSatisfy({ $0.key == $0.value.id }), history.count <= Self.historyLimit,
              Set(history.map(\.id)).count == history.count
        else { throw DomainError.invalidMacro }
        try MacroGraph.validate(definitions)
    }

    mutating func prune(now: Date) {
        history.removeAll { $0.status.isTerminal && ($0.finishedAt ?? $0.startedAt) < now - Self.retention }
        while history.count >= Self.historyLimit, let index = history.lastIndex(where: { $0.status.isTerminal }) {
            history.remove(at: index)
        }
    }
}

extension SwiftDataLibrary: MacroRepository {
    public func macro(id: MacroID) throws -> MacroDefinition? {
        try current().macros.definitions[id]
    }

    public func macros() throws -> [MacroDefinition] {
        try current().macros.definitions.values.sorted {
            ($0.metadata.order, $0.id.rawValue) < ($1.metadata.order, $1.id.rawValue)
        }
    }

    public func saveMacro(_ macro: MacroDefinition) throws {
        try saveMacro(macro, expectedRevision: nil, requireMatch: false)
    }

    public func saveMacroDraft(_ macro: MacroDefinition, expectedRevision: Int?) throws {
        try saveMacro(macro, expectedRevision: expectedRevision, requireMatch: true)
    }

    private func saveMacro(_ macro: MacroDefinition, expectedRevision: Int?, requireMatch: Bool) throws {
        try commit { state in
            let previous = state.macros.definitions[macro.id]
            if requireMatch, previous?.metadata.revision != expectedRevision {
                throw RepositoryFailure.conflict
            }
            var metadata = macro.metadata
            let revision = previous?.metadata.revision ?? 0
            guard revision < Int.max else { throw DomainError.invalidMacro }
            metadata.revision = revision + 1
            metadata.createdAt = previous?.metadata.createdAt ?? metadata.createdAt
            metadata.updatedAt = max(Date(), metadata.createdAt, previous?.metadata.updatedAt ?? metadata.createdAt)
            state.macros.definitions[macro.id] = try MacroDefinition(
                id: macro.id, name: macro.name, steps: macro.steps, executionPolicy: macro.executionPolicy,
                failurePolicy: macro.failurePolicy, metadata: metadata, variables: macro.variables
            )
        }
    }

    public func deleteMacro(id: MacroID) throws {
        try commit { state in
            guard state.macros.definitions[id] != nil else { throw RepositoryFailure.notFound }
            guard !state.macros.definitions.values.contains(where: { $0.referencedMacros.contains(id) }),
                  !state.macros.history.contains(where: { $0.macroID == id && !$0.status.isTerminal })
            else { throw RepositoryFailure.ownedRecordsExist }
            state.macros.definitions[id] = nil
            for button in Array(state.records.buttonRecords.values) {
                let kept = button.bindings.filter { MacroID(binding: $0) != id }
                if kept != button.bindings {
                    let updated = try DeckButton(id: button.id, deckID: button.deckID, title: button.title,
                                                 position: button.position, appearance: button.appearance,
                                                 isEnabled: button.isEnabled, bindings: kept)
                    try state.records.updateButton(updated, replacing: button)
                }
            }
        }
    }
}

public extension SwiftDataLibrary {
    func macroHistory() throws -> [MacroRunRecord] {
        let cutoff = Date() - MacroRecords.retention
        return try current().macros.history.filter { record in
            !record.status.isTerminal || (record.finishedAt ?? record.startedAt) >= cutoff
        }
    }

    func beginMacroRun(_ run: MacroRunRecord) throws {
        try commit { state in
            guard !run.status.isTerminal, !state.macros.history.contains(where: { $0.id == run.id })
            else { throw DomainError.invalidExecution }
            state.macros.prune(now: Date())
            state.macros.history.insert(run, at: 0)
        }
    }

    func finishMacroRun(_ run: MacroRunRecord) throws {
        try commit { state in
            guard run.status.isTerminal, let index = state.macros.history.firstIndex(where: { $0.id == run.id }),
                  !state.macros.history[index].status.isTerminal,
                  state.macros.history[index].macroID == run.macroID,
                  state.macros.history[index].revision == run.revision
            else { throw DomainError.invalidExecution }
            state.macros.history[index] = run
        }
    }

    func markInterruptedMacroRuns() throws {
        guard try current().macros.history.contains(where: { !$0.status.isTerminal }) else { return }
        try commit { state in
            for index in state.macros.history.indices where !state.macros.history[index].status.isTerminal {
                state.macros.history[index].status = .interrupted
                let started = state.macros.history[index].startedAt
                state.macros.history[index].finishedAt = max(Date(), started)
            }
        }
    }

    func clearMacroHistory() throws {
        try commit { $0.macros.history.removeAll { $0.status.isTerminal } }
    }
}
