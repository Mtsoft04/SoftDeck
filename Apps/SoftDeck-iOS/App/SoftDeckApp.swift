import SoftDeckDesignSystem
import SwiftUI

@main
struct SoftDeckApp: App {
    @State private var theme = SDThemeManager()
    @State private var bootstrap = AppBootstrapper.live()
    private let idleTimer = IdleTimer()
    private let legacyAppearance = SDDefaultsThemeStore(defaults: .standard).loadAppearance() ?? .dark

    var body: some Scene {
        WindowGroup {
            SDThemeEnvironment(manager: theme) {
                AppRootView(
                    bootstrap: bootstrap, theme: theme, idleTimer: idleTimer, initialAppearance: legacyAppearance
                )
            }
        }
    }
}
