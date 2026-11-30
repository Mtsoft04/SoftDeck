import AppKit
import SoftDeckDesignSystem
import SwiftUI

@MainActor
final class AgentAppDelegate: NSObject, NSApplicationDelegate {
    let dependencies = AgentDependencies.live()
    let router = AgentRouter()
    lazy var model = AgentState(dependencies: dependencies) { visible in
        NSApplication.shared.setActivationPolicy(visible ? .regular : .accessory)
    }

    private var bootstrap: Task<Void, Never>?
    private var directDashboard: NSWindow?

    func applicationDidFinishLaunching(_: Notification) {
        bootstrap = Task {
            await model.bootstrap()
            if CommandLine.arguments.contains("--show-dashboard") {
                openDashboard()
            }
        }
    }

    func applicationDidBecomeActive(_: Notification) {
        model.refreshPermissions()
        model.refreshLogin()
    }

    func applicationWillTerminate(_: Notification) {
        bootstrap?.cancel()
        model.pairing.stop()
        model.control.stop()
        model.localActions.stop()
        model.lifecycle.shutdown()
    }

    private func openDashboard() {
        let content = SDThemeEnvironment(manager: dependencies.theme) {
            AgentDashboard(model: model, router: router)
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = agentText("SoftDeck Dashboard")
        window.identifier = NSUserInterfaceItemIdentifier(AgentRouter.dashboard)
        window.contentMinSize = NSSize(width: 690, height: 480)
        window.setContentSize(NSSize(width: 930, height: 650))
        window.isReleasedWhenClosed = false
        window.center()
        directDashboard = window
        NSApplication.shared.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        activate()
    }

    func activate() {
        NSApplication.shared.activate()
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }
}
