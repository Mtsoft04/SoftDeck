import SoftDeckDesignSystem
import Testing

@Test func spacingScaleIsPositiveAndOrdered() {
    let scale: any SpacingScale.Type = DeckSpacing.self

    #expect(scale.compact > 0)
    #expect(scale.compact < scale.standard)
    #expect(scale.standard < scale.spacious)
}
