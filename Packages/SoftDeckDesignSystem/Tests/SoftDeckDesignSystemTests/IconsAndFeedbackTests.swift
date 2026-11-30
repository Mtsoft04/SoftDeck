import SoftDeckDesignSystem
import SoftDeckModels
import Testing

@MainActor
@Test func invalidSymbolUsesSystemFallbackAndKnownSymbolsSurvive() {
    #expect(SDIcon.resolvedSymbol("invalid.softdeck.symbol") == SDIcon.fallback)
    #expect(SDIcon.resolvedSymbol("keyboard") == "keyboard")
}

@Test func categoriesUseDomainMappingsAndSupportOverrides() {
    let categories: [ActionCategory] = [
        .application, .keyboard, .system, .media, .http, .macro, .artificialIntelligence, .navigation, .plugin,
    ]
    let icons = categories.map { SDActionAppearance.resolve(category: $0).icon }
    #expect(Set(icons).count == categories.count)
    #expect(SDActionAppearance.resolve(category: .keyboard).icon == .symbol("keyboard"))
    let override = SDActionAppearance(icon: .emoji("✨"), color: SDRGB(0x123456))
    #expect(SDActionAppearance.resolve(category: .keyboard, override: override) == override)
    #expect(SDConnectionPresentation(state: .disconnected).label == "Disconnected")
    #expect(SDConnectionPresentation(state: .failed(.timeout)).tone == .error)
}

@MainActor
@Test func hapticPreferenceSuppressesDisabledEvents() {
    let output = RecordingHaptics()
    let haptics = SDHaptics(output: output)
    haptics.play(.selection, enabled: false)
    haptics.play(.selection, enabled: true)
    haptics.play(.warning, enabled: true)
    #expect(output.played == [.selection, .warning])
}

@MainActor
private final class RecordingHaptics: SDHapticFeedback {
    private(set) var played: [SDFeedback] = []

    func play(_ feedback: SDFeedback) {
        played.append(feedback)
    }
}
