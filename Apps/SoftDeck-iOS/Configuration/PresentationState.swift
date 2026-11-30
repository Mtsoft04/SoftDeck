import Observation
import SoftDeckCore
import SoftDeckModels

@MainActor
@Observable
final class AppLifecycleModel {
    enum Phase { case inactive, active, background }

    private(set) var phase: Phase = .inactive

    func update(_ phase: Phase) {
        self.phase = phase
    }
}

@MainActor
@Observable
final class ControlSelection {
    private(set) var activeProfileID: ProfileID?
    private(set) var activeDeckID: DeckID?
    private(set) var selectedDeviceID: DeviceID?
    private let events: any EventPublishing

    init(events: any EventPublishing) {
        self.events = events
    }

    func select(profile: Profile?) async {
        guard activeProfileID != profile?.id else { return }
        let clearedDeck = activeDeckID != nil
        activeProfileID = profile?.id
        activeDeckID = nil
        await events.publish(.activeProfileChanged(profile?.id))
        if clearedDeck {
            await events.publish(.activeDeckChanged(nil))
        }
    }

    func select(deck: Deck?) async throws {
        guard deck == nil || deck?.profileID == activeProfileID else { throw RepositoryFailure.invalidOwner }
        guard activeDeckID != deck?.id else { return }
        activeDeckID = deck?.id
        await events.publish(.activeDeckChanged(deck?.id))
    }

    func select(device: Device?) {
        selectedDeviceID = device?.id
    }
}

@MainActor
@Observable
final class ApplicationSettingsModel {
    private(set) var value: ApplicationSettings?
    private(set) var problem: ApplicationProblem?
    private let useCases: SettingsUseCases
    private let logger: AppLogger

    init(useCases: SettingsUseCases, logger: AppLogger) {
        self.useCases = useCases
        self.logger = logger
    }

    func load() async {
        do {
            let settings = try await useCases.getApplicationSettings()
            try Task.checkCancellation()
            value = settings
            problem = nil
        } catch {
            guard !Task.isCancelled, let problem = ApplicationProblem(error) else { return }
            self.problem = problem
            logger.record(.settingsLoadFailed)
        }
    }
}
