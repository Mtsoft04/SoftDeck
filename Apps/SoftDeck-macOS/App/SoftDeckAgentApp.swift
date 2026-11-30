import SoftDeckDesignSystem
import SwiftUI

@main
struct SoftDeckAgentApp: App {
    @NSApplicationDelegateAdaptor(AgentAppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            AgentMenu(model: delegate.model, router: delegate.router, activate: delegate.activate, quit: delegate.quit)
        } label: {
            Label(delegate.dependencies.configuration.displayName,
                  systemImage: delegate.model.status.isRunning ? "rectangle.grid.2x2.fill" : "rectangle.grid.2x2")
                .accessibilityLabel(agentText("SoftDeck Agent"))
        }

        Window(agentText("SoftDeck Dashboard"), id: AgentRouter.dashboard) {
            SDThemeEnvironment(manager: delegate.dependencies.theme) {
                AgentDashboard(model: delegate.model, router: delegate.router)
            }
            .frame(minWidth: 690, minHeight: 480)
        }
        .defaultSize(width: 930, height: 650)
        .commands { StudioCommands(activate: delegate.activate) }

        Window("SoftDeck Studio", id: AgentRouter.studio) {
            SDThemeEnvironment(manager: delegate.dependencies.theme) {
                StudioWindow(studio: delegate.model.studio, agent: delegate.model)
            }
            .frame(minWidth: 880, minHeight: 540)
        }
        .defaultSize(width: 1180, height: 740)

        Settings {
            SDThemeEnvironment(manager: delegate.dependencies.theme) {
                AgentSettingsView(model: delegate.model)
            }
            .frame(width: 530, height: 460)
        }
    }
}

private struct StudioCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let activate: () -> Void

    var body: some Commands {
        CommandMenu("SoftDeck Studio") {
            Button(agentText("Open Studio")) {
                activate()
                openWindow(id: AgentRouter.studio)
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
        }
    }
}
