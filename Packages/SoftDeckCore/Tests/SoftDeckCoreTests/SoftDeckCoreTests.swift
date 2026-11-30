import SoftDeckCore
import Testing

@Test func configurationReadsStagingMetadata() {
    let configuration = AppConfiguration(
        infoDictionary: [
            "CFBundleDisplayName": "SoftDeck Agent",
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "1",
            "SoftDeckEnvironment": "staging",
            "SoftDeckLogLevel": "info",
            "SoftDeckDiagnosticsEnabled": "YES",
        ],
        fallbackDisplayName: "SoftDeck"
    )

    #expect(configuration.displayName == "SoftDeck Agent")
    #expect(configuration.environment.rawValue == "staging")
    #expect(configuration.version.displayName == "0.1.0 (1)")
    #expect(configuration.features.diagnosticsEnabled)
    #expect(configuration.logLevel.allows(.info))
    #expect(!configuration.logLevel.allows(.debug))
}

@Test func missingMetadataUsesConservativeDefaults() {
    let configuration = AppConfiguration(infoDictionary: [:], fallbackDisplayName: "SoftDeck")

    #expect(configuration.displayName == "SoftDeck")
    #expect(configuration.environment.rawValue == "production")
    #expect(!configuration.features.diagnosticsEnabled)
    #expect(configuration.logLevel == .error)
}
