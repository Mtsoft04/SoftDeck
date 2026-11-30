# Deck button

`SDDeckPresentation` carries a stable `SDDeckSlotID`, title, optional subtitle, icon or custom image reference, state, appearance, radius, optional custom border, badge, progress and accessibility metadata. The styles are colored, minimal, outline, gradient and image. An image ID resolves through the injected image provider.

`SDDeckState` covers normal, pressed, selected, loading, success, error, disabled, editing and empty slot. The native button also supplies real pressed and focus states. Labels, borders and the empty-slot outline supplement color. Progress is clamped to the valid range and included in the accessibility value when present.

```swift
var tile = SDDeckPresentation(id: .occupied(buttonID), title: "Play", appearance: .colored(SDBrandColor.primary.rgb))
tile.icon = .symbol("play.fill")
tile.accessibility = SDAccessibility(label: "Play recording", identifier: "deck-play")

SDDeckButton(tile, editing: isEditing, interactions: SDDeckInteractions { intent in
    switch intent {
    case .edit: selectForEditing(buttonID)
    case .activate: handleActivation(buttonID)
    }
})
```

The tap and long-press hooks receive an explicit edit or activate intent. Loading and disabled tiles cannot dispatch either. Empty slots are actionable only while editing. The edit path can expose menu actions and an `NSItemProvider` drag hook. The caller owns any edit UI or drop handling. Persistent ordering and action execution are outside the component.
