import Foundation

public enum DomainError: String, Error, Sendable {
    case invalidName = "domain.invalid_name"
    case invalidText = "domain.invalid_text"
    case invalidTimestamp = "domain.invalid_timestamp"
    case invalidGrid = "domain.invalid_grid"
    case invalidPosition = "domain.invalid_position"
    case invalidIcon = "domain.invalid_icon"
    case invalidAppearance = "domain.invalid_appearance"
    case invalidVersion = "domain.invalid_version"
    case invalidActionType = "domain.invalid_action_type"
    case invalidConfiguration = "domain.invalid_configuration"
    case invalidRetry = "domain.invalid_retry"
    case invalidTimeout = "domain.invalid_timeout"
    case invalidBindings = "domain.invalid_bindings"
    case invalidMacro = "domain.invalid_macro"
    case recursiveMacro = "domain.recursive_macro"
    case missingMacro = "domain.missing_macro"
    case invalidExecution = "domain.invalid_execution"
}

enum DomainValidation {
    static func name(_ value: String) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 120 else { throw DomainError.invalidName }
        return trimmed
    }

    static func timestamps(from created: Date, through updated: Date) throws {
        guard created.timeIntervalSince1970.isFinite, updated.timeIntervalSince1970.isFinite, updated >= created else {
            throw DomainError.invalidTimestamp
        }
    }
}
