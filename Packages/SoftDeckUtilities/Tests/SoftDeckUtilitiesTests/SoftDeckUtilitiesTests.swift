import SoftDeckUtilities
import Testing

@Test func nonBlankTrimsWhitespaceAndPreservesInnerSpaces() {
    #expect(" \n\t ".nonBlank == nil)
    #expect("  SoftDeck Agent\n".nonBlank == "SoftDeck Agent")
}
