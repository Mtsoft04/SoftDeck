# Expression engine

The evaluator walks a bounded Codable tree. It supports typed equality, integer ordering, string contains and empty checks, variable existence, short-circuit boolean composition, previous-step success and the pinned session’s connection status. Invalid operands fail explicitly. The builder offers a subset of expression presets and preserves advanced imported expression trees when editing other fields.
