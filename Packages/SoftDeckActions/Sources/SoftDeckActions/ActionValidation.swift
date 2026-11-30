import SoftDeckModels

public enum ActionValidationIssue: Equatable, Sendable {
    case missingField(String)
    case unknownField(String)
    case invalidType(String)
}

public struct ActionValidationResult: Equatable, Sendable {
    public let issues: [ActionValidationIssue]
    public var isValid: Bool {
        issues.isEmpty
    }

    public init(issues: [ActionValidationIssue] = []) {
        self.issues = issues
    }
}

public extension ActionConfigurationSchema {
    func validate(_ configuration: ActionConfiguration) -> ActionValidationResult {
        var issues: [ActionValidationIssue] = []
        for key in fields.keys.sorted() {
            guard let field = fields[key] else { continue }
            if let value = configuration.values[key] {
                if !field.kind.matches(value) {
                    issues.append(.invalidType(key))
                }
            } else if field.isRequired {
                issues.append(.missingField(key))
            }
        }
        for key in configuration.values.keys.sorted() where fields[key] == nil {
            issues.append(.unknownField(key))
        }
        return ActionValidationResult(issues: issues)
    }
}
