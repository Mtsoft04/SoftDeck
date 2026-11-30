import Foundation
import SoftDeckDesignSystem
import Testing

@Test func keepsBrandColorsAndSelectsReadableText() {
    #expect(SDBrandColor.allCases.map(\.rawValue) == [0x6366F1, 0x8B5CF6, 0x06B6D4, 0x22C55E, 0xF59E0B, 0xEF4444])
    for color in SDBrandColor.allCases {
        #expect(color.rgb.contrast(with: color.rgb.readableForeground) >= 4.5)
    }
    #expect(SDRGB(0xFFFFFF).contrast(with: SDRGB(0x000000)) == 21)
}

@Test func appearanceResolutionIncludesSystemAndOLED() {
    #expect(SDTheme().appearance == .dark)
    #expect(SDTheme(mode: .system, systemScheme: .light).appearance == .light)
    #expect(SDTheme(mode: .system, systemScheme: .dark).appearance == .dark)
    #expect(SDTheme(mode: .light, systemScheme: .dark).appearance == .light)
    #expect(SDTheme(mode: .oled).palette[.background].hex == 0)
    #expect(SDTheme(mode: .dark).palette[.background].hex == 0x0D1017)
}

@Test func paletteHasAccessibleSemanticTextOnEveryExpectedSurface() {
    let modes: [SDThemeMode] = [.light, .dark, .oled]
    let backgrounds: [SDColorRole] = [.background, .surface, .elevated, .interactive]
    let text: [SDColorRole] = [.textPrimary, .textSecondary, .textMuted, .success, .warning, .error, .information]

    for mode in modes {
        let standard = SDTheme(mode: mode).palette
        let increased = SDTheme(mode: mode, increasedContrast: true).palette
        #expect(standard[.border] != increased[.border])
        #expect(Set(SDColorRole.allCases.map(\.rawValue)).count == 16)
        for background in backgrounds {
            for role in text {
                #expect(standard[role].contrast(with: standard[background]) >= 4.5)
                #expect(increased[role].contrast(with: increased[background]) >= 4.5)
            }
            #expect(standard[.focus].contrast(with: standard[background]) >= 3)
        }
    }
}

@MainActor
@Test func savesThemeAndRestoresAcrossManagerInstances() throws {
    let suite = "SoftDeckDesignSystemTests.Theme"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = SDDefaultsThemeStore(defaults: defaults)
    let manager = SDThemeManager(store: store)
    #expect(manager.mode == .dark)
    manager.mode = .oled
    #expect(SDThemeManager(store: store).mode == .oled)
    manager.mode = .system
    #expect(SDThemeManager(store: store).mode == .system)
}

@Test func motionHonorsPreferenceAndControlsMeetTouchTargets() {
    #expect(SDMotion.fast.seconds == 0.15)
    #expect(SDMotion.success.animation(reduceMotion: true) == nil)
    #expect(SDMotion.normal.animation(reduceMotion: false) != nil)
    #expect(SDControlSize.allCases.allSatisfy { $0.minimumHeight >= 44 })
    #expect(SDSize.deckMinimum >= SDSize.touchTarget)
}
