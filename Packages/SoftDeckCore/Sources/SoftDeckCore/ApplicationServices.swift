import SoftDeckModels

public struct ApplicationRepositories: Sendable {
    public let profiles: any ProfileRepository
    public let decks: any DeckRepository
    public let buttons: any ButtonRepository
    public let devices: any DeviceRepository
    public let settings: any SettingsRepository
    public let macros: any MacroRepository

    public init(
        profiles: any ProfileRepository, decks: any DeckRepository, buttons: any ButtonRepository,
        devices: any DeviceRepository, settings: any SettingsRepository, macros: any MacroRepository
    ) {
        self.profiles = profiles
        self.decks = decks
        self.buttons = buttons
        self.devices = devices
        self.settings = settings
        self.macros = macros
    }
}

public struct ApplicationServices: Sendable {
    public let profiles: ProfileUseCases
    public let decks: DeckUseCases
    public let buttons: ButtonUseCases
    public let devices: DeviceUseCases
    public let settings: SettingsUseCases

    public init(repositories: ApplicationRepositories, context: MutationContext) {
        profiles = ProfileUseCases(repository: repositories.profiles, context: context)
        decks = DeckUseCases(repository: repositories.decks, context: context)
        buttons = ButtonUseCases(repository: repositories.buttons, context: context)
        devices = DeviceUseCases(repository: repositories.devices)
        settings = SettingsUseCases(repository: repositories.settings, events: context.events)
    }
}
