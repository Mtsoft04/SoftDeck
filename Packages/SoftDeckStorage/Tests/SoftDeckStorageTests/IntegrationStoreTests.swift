import Foundation
import SoftDeckModels
@testable import SoftDeckStorage
import Testing

@Test func integrationQuotaSurvivesReopenAndUnconfirmedRunsAreNeverReplayed() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appending(path: "Library.store")
    let store = try await SwiftDataLibrary.open(at: url)
    let now = Date(timeIntervalSince1970: 100_000)
    var draft = IntegrationDefinition()
    draft.name = "Service"
    draft.endpoint = "https://example.com"
    draft.dailyLimit = 1
    let definition = try await store.saveIntegration(draft, expectedRevision: nil)
    _ = try await store.reserveIntegration(definition, date: now)
    let restored = try await SwiftDataLibrary.open(at: url)
    try await restored.interruptIntegrationRuns()
    #expect(try await restored.integrations() == [definition])
    #expect(try await restored.integrationRuns().first?.failure == .unknownOutcome)
    await #expect(throws: IntegrationFailure.budgetExceeded) {
        try await restored.reserveIntegration(definition, date: now + 60)
    }
    let changed = try await restored.saveIntegration(definition, expectedRevision: definition.revision)
    #expect(changed.revision == definition.revision + 1)
    await #expect(throws: IntegrationFailure.invalidConfiguration) {
        try await restored.reserveIntegration(definition, date: now + 86401)
    }
    _ = try await restored.reserveIntegration(changed, date: now + 86401)
}

@Test func earlierLibraryArchiveLoadsWithoutIntegrationRecords() throws {
    let archive = try JSONEncoder().encode(LibraryArchive(LocalLibraryState()))
    var json = try #require(try JSONSerialization.jsonObject(with: archive) as? [String: Any])
    json["integrations"] = nil
    let restored = try JSONDecoder().decode(LibraryArchive.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(try restored.restored().integrations.definitions.isEmpty)
    #expect(try restored.restored().integrations.runs.isEmpty)
}

@Test func integrationAIQuotaReservesTheOutputCapAndSeparatesEnvironmentPresets() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    let environment = IntegrationEnvironment(name: "Staging", origin: "https://staging.example.com")
    try await store.saveIntegrationEnvironment(environment)
    #expect(try await store.integrationEnvironments() == [environment])
    var draft = IntegrationDefinition()
    draft.name = "Prompt"
    draft.kind = .openAI
    draft.providerModel = "fixture"
    draft.body = "Fixture text"
    draft.tokenLimit = 1024
    draft.dailyOutputTokenBudget = 1024
    let saved = try await store.saveIntegration(draft, expectedRevision: nil)
    let timestamp = Date(timeIntervalSince1970: 100_000)
    let first = try await store.reserveIntegration(saved, date: timestamp)
    #expect(first.reservedOutputTokens == 1024)
    await #expect(throws: IntegrationFailure.budgetExceeded) {
        try await store.reserveIntegration(saved, date: timestamp + 10)
    }
    let next = try await store.reserveIntegration(saved, date: timestamp + 86401)
    #expect(next.reservedOutputTokens == 1024)
}

@Test func integrationThirtyDayQuotaRemainsAfterTheDailyWindowEnds() async throws {
    let store = try await SwiftDataLibrary.open(inMemory: true)
    var draft = IntegrationDefinition()
    draft.name = "Limited service"
    draft.endpoint = "https://example.com/status"
    draft.monthlyLimit = 1
    draft.credential = CredentialID()
    let copy = draft.duplicated(name: "Copy")
    #expect(copy.id != draft.id)
    #expect(copy.endpoint == draft.endpoint)
    #expect(copy.credential == nil)
    #expect(!copy.enabled)

    let saved = try await store.saveIntegration(draft, expectedRevision: nil)
    let timestamp = Date(timeIntervalSince1970: 100_000)
    _ = try await store.reserveIntegration(saved, date: timestamp)
    await #expect(throws: IntegrationFailure.budgetExceeded) {
        try await store.reserveIntegration(saved, date: timestamp + 86401)
    }
    _ = try await store.reserveIntegration(saved, date: timestamp + 31 * 86400)
}
