import Foundation
import Observation
import SoftDeckCloud
import SoftDeckCore
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckStorage

@MainActor
@Observable
final class AppBootstrapper {
    enum State {
        case idle
        case loading
        case ready(LibraryModel)
        case failed
    }

    private(set) var state: State = .idle
    private let open: @Sendable () async throws -> SwiftDataLibrary
    private let isolatedUITest: Bool

    init(isolatedUITest: Bool = false, open: @escaping @Sendable () async throws -> SwiftDataLibrary) {
        self.isolatedUITest = isolatedUITest
        self.open = open
    }

    static func live() -> AppBootstrapper {
        #if DEBUG
            let token = ProcessInfo.processInfo.environment["SOFTDECK_UI_TEST_STORE"]
            if let id = token.flatMap(UUID.init(uuidString:)) {
                let filename = "SoftDeckTest-\(id.uuidString).store"
                let file = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
                return AppBootstrapper(isolatedUITest: true) { try await SwiftDataLibrary.open(at: file) }
            }
        #endif
        return AppBootstrapper { try await SwiftDataLibrary.open() }
    }

    func start(appearance: SDThemeMode, templateURL: URL? = Bundle.main.url(
        forResource: "StarterProfiles", withExtension: "json"
    )) async {
        switch state {
        case .loading, .ready: return
        case .idle, .failed: state = .loading
        }

        let logger = AppLogger(subsystem: "com.softmanh.softdeck.ios", minimumLevel: .info)
        do {
            let store = try await open()
            if try await !store.isInitialized() {
                let templates = try await StarterTemplates.load(from: templateURL)
                try await store.initializeIfNeeded(templates, appearance: appearance)
            }
            try await store.markInterruptedMacroRuns()
            try await store.interruptIntegrationRuns()
            let model = LibraryModel(store: store, dependencies: .local(library: store, isolatedUITest: isolatedUITest))
            try await model.reload()
            try await model.macros.refresh()
            await model.integrations.reload()
            await model.plugins.reload()
            try Task.checkCancellation()
            state = .ready(model)
            if !isolatedUITest {
                Task { await LocalBackupSchedule.runIfEnabled(library: store) }
            }
            model.dependencies.logger.record(.applicationStarted)
        } catch is CancellationError {
            state = .failed
        } catch {
            logger.record(.localOperationFailed)
            state = .failed
        }
    }
}
