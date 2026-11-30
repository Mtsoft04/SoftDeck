# Grid system

`SDGridLayout` adapts `SoftDeckModels.GridLayout`. Its domain rows and columns define slot count and the maximum adaptive column count. Occupied slots keep their typed button IDs and empty slots use their domain coordinates. Reflow preserves row-major ordering and IDs.

With adaptive columns, the grid reduces columns to fit a preferred tile minimum and spacing. At an accessibility text size it requests a 192 pt preferred minimum to leave room for long titles. With fixed columns, and for frames narrower than one accessible tile, the grid retains its minimum content width and enables horizontal scrolling. It always scrolls vertically. Height is a minimum so longer labels can grow. Square uses a 1:1 minimum ratio, and rectangular targets 1.45:1 subject to the touch target and content minimums.

```swift
let layout = try SoftDeckModels.GridLayout(rows: 3, columns: 5)
let board = try SDDeckBoard(layout: layout, occupied: occupiedSlots)
let configuration = try SDGridLayout(layout: layout, columns: .adaptive)

let grid = try SDDeckGrid(configuration: configuration, board: board, editing: isEditing) { slot, radius, editing in
    tile(for: slot, radius: radius, editing: editing)
}
```

A board validates coordinates and duplicate IDs once when topology changes. The grid uses one container measurement and a lazy grid. Supply it a bounded parent height and honor the parent's safe area. It is a scrolling content region, so embed it as a sibling of other scroll views where practical. Tests cover 15, 32 and 64 slots and several container widths.
