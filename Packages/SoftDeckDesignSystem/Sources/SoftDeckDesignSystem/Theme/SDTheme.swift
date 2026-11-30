import Observation
import SoftDeckModels
import SwiftUI

public typealias SDThemeMode = ApplicationAppearance

extension ApplicationAppearance {
    public var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        case .oled: "OLED Black"
        }
    }

    var preferredScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark, .oled: .dark
        }
    }
}

public enum SDAppearance: String, CaseIterable, Sendable {
    case light, dark, oled
}

public struct SDTheme: Sendable {
    public let appearance: SDAppearance
    public let palette: SDPalette

    public init(mode: SDThemeMode = .dark, systemScheme: ColorScheme = .dark, increasedContrast: Bool = false) {
        appearance = switch mode {
        case .light: .light
        case .dark: .dark
        case .oled: .oled
        case .system: systemScheme == .dark ? .dark : .light
        }
        palette = SDPalette(appearance: appearance, increasedContrast: increasedContrast)
    }

    public subscript(_ role: SDColorRole) -> Color {
        palette[role].color
    }
}

@MainActor
public protocol SDThemePreferenceStore {
    func loadAppearance() -> SDThemeMode?
    func saveAppearance(_ mode: SDThemeMode)
}

@MainActor
public struct SDDefaultsThemeStore: SDThemePreferenceStore {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults, key: String = "softdeck.appearance.v1") {
        self.defaults = defaults
        self.key = key
    }

    public func loadAppearance() -> SDThemeMode? {
        defaults.string(forKey: key).flatMap(SDThemeMode.init(rawValue:))
    }

    public func saveAppearance(_ mode: SDThemeMode) {
        defaults.set(mode.rawValue, forKey: key)
    }
}

@MainActor
@Observable
public final class SDThemeManager {
    public var mode: SDThemeMode {
        didSet {
            if oldValue != mode {
                store?.saveAppearance(mode)
            }
        }
    }

    private let store: (any SDThemePreferenceStore)?

    public init(mode: SDThemeMode = .dark, store: (any SDThemePreferenceStore)? = nil) {
        self.store = store
        self.mode = store?.loadAppearance() ?? mode
    }
}

public extension EnvironmentValues {
    @Entry var sdTheme = SDTheme()
}

public struct SDThemeEnvironment<Content: View>: View {
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let manager: SDThemeManager
    private let content: Content

    public init(manager: SDThemeManager, @ViewBuilder content: () -> Content) {
        self.manager = manager
        self.content = content()
    }

    public var body: some View {
        let theme = SDTheme(mode: manager.mode, systemScheme: systemScheme, increasedContrast: contrast == .increased)
        content
            .environment(\.sdTheme, theme)
            .tint(theme[.selection])
            .preferredColorScheme(manager.mode.preferredScheme)
            .animation(SDMotion.normal.animation(reduceMotion: reduceMotion), value: manager.mode)
    }
}

public struct SDThemePicker: View {
    @Binding private var mode: SDThemeMode

    public init(manager: SDThemeManager) {
        _mode = Bindable(manager).mode
    }

    public init(selection: Binding<SDThemeMode>) {
        _mode = selection
    }

    public var body: some View {
        Picker("Appearance", selection: $mode) {
            ForEach(SDThemeMode.allCases, id: \.self) { mode in Text(mode.label).tag(mode) }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("sd-appearance-picker")
    }
}
