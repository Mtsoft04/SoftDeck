import SoftDeckModels

public struct DeviceUseCases: Sendable {
    private let repository: any DeviceRepository

    public init(repository: any DeviceRepository) {
        self.repository = repository
    }

    public func listKnownDevices() async throws -> [Device] {
        try await repository.knownDevices()
    }
}

public struct SettingsUseCases: Sendable {
    private let repository: any SettingsRepository
    private let events: any EventPublishing

    public init(repository: any SettingsRepository, events: any EventPublishing) {
        self.repository = repository
        self.events = events
    }

    public func getApplicationSettings() async throws -> ApplicationSettings {
        try await repository.settings()
    }

    public func updateApplicationSettings(_ settings: ApplicationSettings) async throws {
        try await repository.saveSettings(settings)
        await events.publish(.settingsChanged(settings))
    }
}
