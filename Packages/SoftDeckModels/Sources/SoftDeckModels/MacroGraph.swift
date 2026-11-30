public enum MacroGraph {
    private struct Budget {
        let depth: Int
        let steps: Int
    }

    public static func validate(_ macros: [MacroID: MacroDefinition]) throws {
        var path: Set<MacroID> = []
        var budgets: [MacroID: Budget] = [:]
        for id in macros.keys {
            _ = try budget(for: id, macros: macros, path: &path, budgets: &budgets)
        }
    }

    private static func budget(
        for id: MacroID, macros: [MacroID: MacroDefinition], path: inout Set<MacroID>, budgets: inout [MacroID: Budget]
    ) throws -> Budget {
        if let budget = budgets[id] {
            guard path.count + budget.depth <= MacroDefinition.maximumCallDepth else { throw DomainError.invalidMacro }
            return budget
        }
        guard let macro = macros[id] else { throw DomainError.missingMacro }
        guard !path.contains(id) else { throw DomainError.recursiveMacro }
        guard path.count < MacroDefinition.maximumCallDepth else { throw DomainError.invalidMacro }
        path.insert(id)
        defer { path.remove(id) }

        var depth = 1
        var steps = macro.expandedLocalStepCount
        for (reference, occurrences) in macro.referenceOccurrences {
            let child = try budget(for: reference, macros: macros, path: &path, budgets: &budgets)
            depth = max(depth, 1 + child.depth)
            steps += child.steps * occurrences
            guard steps <= MacroDefinition.maximumStepCount else { throw DomainError.invalidMacro }
        }
        let budget = Budget(depth: depth, steps: steps)
        budgets[id] = budget
        return budget
    }
}
