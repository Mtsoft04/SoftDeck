import Foundation
import Observation
import SoftDeckModels
import SwiftUI

enum AppRoute: Hashable {
    case dashboard
    case deck(DeckID?)
    case profiles
    case profileDetail(ProfileID)
    case devices
    case deviceDetail(DeviceID)
    case settings
}

@MainActor
@Observable
final class AppNavigation {
    var tab: ShellTab = .deck
    var modal: ShellModal?
    private var paths: [ShellTab: [AppRoute]] = [:]

    func binding(for tab: ShellTab) -> Binding<[AppRoute]> {
        Binding(get: { self.paths[tab, default: []] }, set: { routes in
            var seen: Set<AppRoute> = []
            self.paths[tab] = routes.filter { seen.insert($0).inserted }
        })
    }

    func present(_ modal: ShellModal) {
        guard self.modal == nil else { return }
        self.modal = modal
    }

    func go(to tab: ShellTab) {
        modal = nil
        self.tab = tab
    }

    func show(_ routes: [AppRoute]) {
        binding(for: tab).wrappedValue = routes.filter { $0 != .dashboard }
        modal = nil
    }
}

enum ShellTab: String, CaseIterable, Identifiable {
    case deck, profiles, devices, settings

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .deck: localized("Deck")
        case .profiles: localized("Profiles")
        case .devices: localized("Devices")
        case .settings: localized("Settings")
        }
    }

    var icon: String {
        switch self {
        case .deck: "square.grid.2x2"
        case .profiles: "square.stack"
        case .devices: "desktopcomputer"
        case .settings: "gearshape"
        }
    }
}

enum ShellModal: Identifiable {
    case fullscreen, onboarding, agentSetup, pairing, profile(Profile?), deckEditor(DeckID)
    case macros, integrations, plugins
    #if DEBUG
        case gallery
    #endif

    var id: String {
        switch self {
        case .fullscreen: "fullscreen"
        case .onboarding: "onboarding"
        #if DEBUG
            case .gallery: "gallery"
        #endif
        case .agentSetup: "agent-setup"
        case .pairing: "pairing"
        case .macros: "macros"
        case .integrations: "integrations"
        case .plugins: "plugins"
        case let .profile(profile): profile?.id.rawValue.uuidString ?? "new-profile"
        case let .deckEditor(deck): "editor-" + deck.rawValue.uuidString
        }
    }
}
