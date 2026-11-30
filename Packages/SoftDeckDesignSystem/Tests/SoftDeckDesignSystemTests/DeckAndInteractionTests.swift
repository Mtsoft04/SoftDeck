import Foundation
import SoftDeckDesignSystem
import SoftDeckModels
import Testing

@Test func fixedGridUsesScrollingAndAdaptiveGridUsesAvailableWidth() throws {
    let domain = try GridLayout(rows: 3, columns: 5)
    let fixed = try SDGridLayout(layout: domain, columns: .fixed, spacing: 12)
    let adaptive = try SDGridLayout(layout: domain, spacing: 12)
    #expect(fixed.measure(width: 320).requiredWidth == 408)
    #expect(fixed.measure(width: 320).columns == 5)
    let compact = adaptive.measure(width: 320)
    #expect(compact.columns == 3)
    #expect(compact.rows == 5)
    #expect(compact.itemWidth >= SDSize.touchTarget)
    #expect(adaptive.measure(width: 320, accessibilitySize: true).columns == 1)
    #expect(adaptive.measure(width: 8).requiredWidth >= SDSize.touchTarget)
    #expect(adaptive.measure(width: .nan).columns == 1)
    #expect(adaptive.measure(width: 728).columns == 5)
}

@Test func gridValidatesPublicConfigurationAndStableIdentifiers() throws {
    let domain = try GridLayout(rows: 2, columns: 3)
    let position = try GridPosition(row: 0, column: 0)
    let outside = try GridPosition(row: 0, column: 3)
    let id = ButtonID(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)))
    let slot = SDDeckSlot(position: position, buttonID: id)
    #expect(throws: SDGridError.invalidSpacing) { try SDGridLayout(layout: domain, spacing: -.infinity) }
    #expect(throws: SDGridError.invalidMinimum) { try SDGridLayout(layout: domain, minimum: 40) }
    #expect(throws: SDGridError.invalidSlot) { try SDDeckSlot.slots(in: domain, occupied: [slot, slot]) }
    let invalidSlot = SDDeckSlot(position: outside)
    #expect(throws: SDGridError.invalidSlot) { try SDDeckSlot.slots(in: domain, occupied: [invalidSlot]) }
    let slots = try SDDeckSlot.slots(in: domain, occupied: [slot])
    #expect(slots.count == 6)
    #expect(slots.first?.id == .occupied(id))
    #expect(slots.last?.buttonID == nil)
}

@Test(arguments: [15, 32, 64])
func sampleGridSizesRetainAllRowsAndSlots(count: Int) throws {
    let columns = count == 15 ? 5 : 8
    let layout = try GridLayout(rows: count / columns, columns: columns)
    let configuration = try SDGridLayout(layout: layout, shape: .rectangular)
    let slots = try SDDeckSlot.slots(in: layout, occupied: [])
    #expect(Set(slots.map(\.id)).count == count)
    for width in [280.0, 380, 680, 1100] {
        let metrics = configuration.measure(width: width)
        #expect(metrics.rows * metrics.columns >= count)
        #expect(metrics.minimumItemHeight >= 44)
        #expect(metrics.itemWidth >= 44)
    }
}

@Test func editingAndLoadingNeverTriggerActivation() {
    #expect(SDDeckState.normal.intent(editing: false) == .activate)
    #expect(SDDeckState.normal.intent(editing: true) == .edit)
    #expect(SDDeckState.editing.intent(editing: false) == .edit)
    #expect(SDDeckState.emptySlot.intent(editing: false) == nil)
    #expect(SDDeckState.emptySlot.intent(editing: true) == .edit)
    #expect(SDDeckState.loading.intent(editing: true) == nil)
    #expect(SDDeckState.disabled.intent(editing: false) == nil)
}

@Test func deckAccessibilityPreservesFullTitleHintAndIdentifier() throws {
    let title = "Render the full recording with an intentionally long display title"
    var tile = try SDDeckPresentation(id: .empty(GridPosition(row: 0, column: 0)), title: title, state: .loading)
    tile.accessibility = SDAccessibility(label: title, hint: "Queues the render", identifier: "render-tile")
    tile.subtitle = "Recording"
    #expect(tile.accessibilityMetadata.label == title)
    #expect(tile.accessibilityMetadata.hint == "Queues the render")
    #expect(tile.accessibilityMetadata.identifier == "render-tile")
    #expect(tile.accessibilityMetadata.value == "Recording, Loading")
}
