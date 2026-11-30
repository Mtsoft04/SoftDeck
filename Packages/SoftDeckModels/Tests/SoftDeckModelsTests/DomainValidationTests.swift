import Foundation
import SoftDeckModels
import Testing

@Test func identifiersUseIdenticalStableUUIDEncodingAcrossDomainTypes() throws {
    let uuid = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000123"))
    let data = try JSONEncoder().encode(DeviceID(uuid))
    let decoder = JSONDecoder()
    #expect(try decoder.decode(ProfileID.self, from: data) == ProfileID(uuid))
    #expect(try decoder.decode(DeckID.self, from: data) == DeckID(uuid))
    #expect(try decoder.decode(ButtonID.self, from: data) == ButtonID(uuid))
    #expect(try decoder.decode(ActionID.self, from: data) == ActionID(uuid))
    #expect(try decoder.decode(ActionBindingID.self, from: data) == ActionBindingID(uuid))
    #expect(try decoder.decode(MacroID.self, from: data) == MacroID(uuid))
    #expect(try decoder.decode(SessionID.self, from: data) == SessionID(uuid))
    #expect(try decoder.decode(MessageID.self, from: data) == MessageID(uuid))
    #expect(try decoder.decode(RequestID.self, from: data) == RequestID(uuid))
    #expect(try decoder.decode(EventID.self, from: data) == EventID(uuid))
    #expect(try decoder.decode(ExecutionID.self, from: data) == ExecutionID(uuid))
    #expect(try decoder.decode(PluginID.self, from: data) == PluginID(uuid))
}

@Test func validatesEntityValuesAndGridBoundaries() throws {
    let grid = try GridLayout(rows: 2, columns: 3)
    #expect(try grid.contains(GridPosition(row: 1, column: 2)))
    #expect(try !grid.contains(GridPosition(row: 2, column: 2)))
    #expect(throws: DomainError.invalidGrid) { try GridLayout(rows: 0, columns: 32) }
    #expect(throws: DomainError.invalidPosition) { try GridPosition(row: 0, column: -1) }
    #expect(throws: DomainError.invalidAppearance) { try ButtonAppearance(tint: 0xFFFF_FFFF) }
    #expect(IconReference(rawValue: "../secrets") == nil)
    let date = Date(timeIntervalSince1970: 1)
    #expect(throws: DomainError.invalidName) {
        try Profile(id: ProfileID(), name: "  ", createdAt: date, updatedAt: date)
    }
    #expect(throws: DomainError.invalidTimestamp) {
        try Profile(id: ProfileID(), name: "Home", createdAt: date, updatedAt: date.addingTimeInterval(-1))
    }
    #expect(throws: DomainError.invalidExecution) {
        try ExecutionResult(id: ExecutionID(), status: .succeeded, startedAt: date)
    }
}

@Test func validatesConfigurationAndVersionAtTheBoundary() throws {
    let decoded = try JSONDecoder().decode(ActionConfiguration.self, from: Data(#"{"flag":true,"count":2}"#.utf8))
    #expect(try decoded == ActionConfiguration(["flag": .boolean(true), "count": .integer(2)]))
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(ActionConfiguration.self, from: Data(#"{"nested":{"a":1}}"#.utf8))
    }
    #expect(throws: DomainError.invalidConfiguration) { try ActionConfiguration(["a.b": .string("x")]) }
    #expect(ActionTypeID(rawValue: "short") == nil)
    #expect(try SemanticVersion("1.2.3-beta.1+001").prerelease == "beta.1")
    #expect(throws: DomainError.invalidVersion) { try SemanticVersion("1.2.3-012") }
}

@Test func validatesTimeoutRetryAndMacroExpansion() throws {
    let timeout = try TimeoutConfiguration(limit: .seconds(4))
    #expect(throws: DomainError.invalidTimeout) { try TimeoutConfiguration(limit: .zero) }
    let policy = try RetryPolicy(maximumRetries: 3, initialDelayMilliseconds: 100, maximumDelayMilliseconds: 150)
    #expect(policy.delay(forRetry: 1) == .milliseconds(100))
    #expect(policy.delay(forRetry: 2) == .milliseconds(150))
    #expect(policy.delay(forRetry: 4) == nil)
    #expect(RetryPolicy.disabled.delay(forRetry: 1) == nil)

    let id = MacroID()
    #expect(throws: DomainError.recursiveMacro) {
        try MacroDefinition(id: id, name: "Macro", steps: [.runMacro(id)],
                            executionPolicy: ExecutionPolicy(timeout: timeout), failurePolicy: .stopOnFailure)
    }
    #expect(throws: DomainError.invalidMacro) {
        let nested = MacroStep.repeatSteps(count: 32, steps: [.delay(.milliseconds(1))])
        let steps = [MacroStep.repeatSteps(count: 32, steps: [nested])]
        return try MacroDefinition(
            id: id, name: "Macro", steps: steps,
            executionPolicy: ExecutionPolicy(timeout: timeout), failurePolicy: .stopOnFailure
        )
    }
}
