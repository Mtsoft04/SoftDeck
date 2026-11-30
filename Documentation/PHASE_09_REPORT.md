# SoftDeck Phase 09 · Visual Deck Editor

## Status

The visual editor is implemented for iPhone and iPad and uses the existing on-device library. The full Phase 09 definition of done remains open for the action catalogue and parameter forms, advanced appearance, and manual device coverage.

## Repository audit and compatibility

The audit reviewed the Phase 01–08 reports, both Xcode schemes and targets, the eight local package manifests, deployment and concurrency settings, domain and SwiftData models, the iOS shell and localization, the design system, the control session, the Agent capability and execution contracts, and the prior tests. Both target builds passed before implementation. Git has an unborn branch with an untracked working tree, so review used targeted source inspection and project validation.

The original editor wrote one tile at a time. A safe resize or swap requires a transaction spanning the deck and all its buttons. The existing SwiftData archive already provides this transaction boundary. The iOS control path exposes typed audio actions, while the Agent’s broader native action registry is local and the synchronized snapshot reports capability summaries. These contracts explain the limited editor action picker.

The workspace, package graph, deployment targets and model schema remain compatible. The V1 archive accepts an absent image dictionary. The existing iOS control path still sends parameterless audio commands through the authenticated session and the Mac’s session-local grant.

## Implemented editor

- Entry from the dashboard’s **Edit Deck** button and each deck on a profile detail. Creating the first deck also opens the editor.
- Adaptive editor with native compact inspector sheet or regular-width inspector sidebar, grid settings and 15-, 32- and 64-cell templates.
- Add, edit, remove, swap, duplicate, copy and paste buttons. Multi-selection supports bulk enable, disable, tint and delete. Directional context and accessibility actions provide alternatives to native drag.
- Inspector supports title, enabled state, SF Symbols, Photos thumbnails, palette and custom RGB colors, and the four Phase 08 audio actions.
- Read-only preview, 20-entry undo and redo, debounced recovery drafts and explicit save with optimistic conflict checking.
- Versioned native `.softdeck` document picker and exporter with a layout preview, asset count, redaction and import-as-new behavior.

## Architecture and source inventory

```text
Apps/SoftDeck-iOS/
  Features/DeckEditor/
    DeckEditorScreen.swift        Entry, recovery load and read-only import preview
    DeckEditorWorkspace.swift     Toolbar, operations and adaptive presentation
    DeckEditorModel.swift         Grid commands, document state and bounded history
    DeckEditorCanvas.swift        Native move, drop, selection and grid settings
    DeckButtonInspector.swift    Tile, appearance and audio configuration
    DeckEditorFiles.swift         Draft actor, Photos transfer and file documents
  Tests/Unit/DeckEditorTests.swift
Packages/SoftDeckStorage/
  Sources/SoftDeckStorage/DeckDocument.swift
Documentation/DeckEditor/
```

Updated the iOS navigation, Home, Library and Profiles views, project file, string catalog, document type declaration and UI tests. Updated SwiftData archive serialization, transactional asset cleanup and storage tests. Added the architecture and verification documents indexed in the editor guide.

- [Design and state](DeckEditor/EDITOR_ARCHITECTURE.md) · [Grid](DeckEditor/GRID_LAYOUT_ENGINE.md) · [Drag](DeckEditor/DRAG_AND_DROP.md)
- [Appearance](DeckEditor/BUTTON_APPEARANCE.md) · [Assets](DeckEditor/ASSET_MANAGEMENT.md) · [Actions](DeckEditor/ACTION_LIBRARY.md)
- [Drafts](DeckEditor/DRAFT_MANAGEMENT.md) · [Persistence](DeckEditor/PERSISTENCE_AND_MIGRATION.md) · [Interchange](DeckEditor/IMPORT_EXPORT_FORMAT.md)
- [Security](DeckEditor/SECURITY.md) · [Accessibility](DeckEditor/ACCESSIBILITY.md) · [Package graph](Architecture/PACKAGE_DEPENDENCIES.md)

## Verification

| Check | Result |
| --- | --- |
| Package manifest validation, resolution and shared builds | All eight passed |
| Shared package tests | 84 passed, including 14 storage and 30 networking |
| iOS Debug build | Simulator and Apple Development signed device builds passed |
| macOS Agent Debug build | Passed |
| iOS and macOS Release builds | Passed |
| iOS unit tests | 15 passed in the final run |
| iPhone Simulator UI | Seven passed in the full run. The editor and relaunch test also passed on the final build |
| iPad Simulator UI | Editor and relaunch test passed on the final build with the side inspector |
| macOS Agent unit tests | 9 passed and one optional Calculator integration check skipped |
| macOS Agent UI | 3 passed on retry after an automation initialization timeout |
| Physical iPhone UI | Editor and relaunch test passed on iPhone 14 Pro Max |
| SwiftLint and SwiftFormat | Passed |
| Strict concurrency | No Swift concurrency diagnostics in final builds |

Storage coverage includes old archives, atomic swaps, stale saves, missing and invalid assets, JPEG re-encoding, image relaunch and removal, size and version checks, import redaction and malformed configuration. The editor tests cover draft recovery and the action execution boundary. Source review included manifest direction, strong types, secret-bearing file patterns, fixed bounds and absence of a new action execution entry point.

### Performance

Debug iPhone 17 Simulator measurements for 200 in-memory swaps on filled decks were 9.3 ms at 15 buttons, 16.7 ms at 32, and 30.6 ms at 64. These timings cover validation and history mutation. Render, image processing, storage latency and on-device frame rate require separate measurement.

### Screenshots

- [iPhone canvas](DeckEditor/Screenshots/iphone-visual-deck-editor.png) · [iPhone inspector](DeckEditor/Screenshots/iphone-button-inspector.png)
- [iPad canvas](DeckEditor/Screenshots/ipad-visual-deck-editor.png) · [iPad side inspector](DeckEditor/Screenshots/ipad-button-inspector.png)
- [Physical iPhone canvas](DeckEditor/Screenshots/physical-iphone-visual-deck-editor.png) · [Physical iPhone inspector](DeckEditor/Screenshots/physical-iphone-button-inspector.png)

## Physical device and manual verification

The iPhone 14 Pro Max received and launched the Apple Development signed Debug build over Xcode’s local network connection after the first deployment attempt timed out. The on-device UI test passed with an isolated library and verified touch editing, undo and redo, preview, save, landscape fullscreen and persistence after relaunch. The signed Mac Agent remained running. After the test, SoftDeck was relaunched with the normal library. For live Mac audio, reconnect to the paired Agent if needed and allow audio for the current session in the Agent Dashboard. Open a deck, set **Mac audio action → Volume Down**, **Apply**, then **Save Deck** and tap the saved button in Control mode.

## Remaining work and Phase 10 handoff

A versioned synchronized action catalogue is needed before the editor can offer schema-driven forms, keyboard and authorized resource pickers, and per-action compatibility details. Image crop and rotate, gradients, typography, per-button border and shadow, custom feedback, additional editor preferences, and system sharing remain open. Draft recovery is based on a matching saved snapshot and retains applied inspector changes. Undo state ends when the editor closes.

Manual coverage remains for drag and context menus on hardware, VoiceOver, pointer and keyboard navigation, the native Photos and Files picker round trip, real audio execution after the editor save, and sustained editor performance on hardware. A physical iPad was unavailable. Extend the existing transactional library before adding profile and folder management in Phase 10. Keep the authorized Mac action contract as the execution boundary.
