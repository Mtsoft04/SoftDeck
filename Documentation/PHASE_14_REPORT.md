# SoftDeck Phase 14 · SoftDeck Studio

## Repository audit and baseline

The audit traced the Phase 01–13 documentation, both workspace targets and eight Swift packages, the macOS Agent lifecycle and native action authorizations, the iOS Deck Editor and profile/folder library, Macro models, Phase 12 HTTP and AI review, Phase 13 plugin validation, SwiftData, image interchange, trusted pairing and the existing WSS routing. Both Debug apps built before implementation. All 134 baseline package tests passed. The working tree has no committed baseline, so the file inventory was reviewed directly.

Studio is a window inside the existing Agent process. It owns a separate local SwiftData workspace and shares the existing Deck model, commands, image processing and recovery format with iOS. The existing LAN service stays the only listener. Its new read method is gated separately from device pairing, audio and metadata grants.

## Implemented scope

| Area | Implementation |
| --- | --- |
| Application shell | Menu bar, Dashboard and application menu entry points. Native sidebar, canvas, inspector, tools and a search palette. |
| Workspace | Create, rename and remove Profiles. Add, rename and remove Decks and folders. Create children from a folder menu. |
| Designer | 32×32 bounds, zoom, validated swap or move, multiple selection, bulk enable/disable/delete, local copy/paste and duplication. |
| Inspector and Actions | Edit button title, symbol, tint, image and enable state. Configure navigation, audio and references to saved Macros or integrations without executing them. |
| Macro and integration configuration | Add, reorder and remove Delay, Message and Stop steps. Create disabled HTTP, webhook and AI definitions using existing validation. Review signed plugin packages. |
| Assets and preview | Shared bounded image import and re-encoding. Preview referenced assets. Inert iPhone and iPad previews with viewport sizing. |
| Revisions and offline editing | Debounced auto-save, atomic recovery draft, optimistic base comparison, integer Deck revision and change summaries, bounded undo and redo, reload-or-copy conflict resolution. |
| Interchange and LAN | Preview and import .softdeck files as copies. Explicitly publish one saved Deck revision. Authorize individual active sessions and preview a downloaded copy on iOS. |

## Source inventory

```text
Apps/SoftDeck-macOS/Features/Studio/
  StudioController.swift
  StudioWindow.swift
  StudioDeckPane.swift
  StudioInspector.swift
  StudioLibraryViews.swift
  StudioWorkflowViews.swift
Apps/SoftDeck-iOS/Features/Settings/StudioDownloadView.swift
Packages/SoftDeckStorage/Sources/SoftDeckStorage/
  DeckEditorModel.swift
  EditorFiles.swift
  StudioRevisions.swift
Documentation/Studio/
```

The two project definitions, Agent composition and menu, iOS Settings and control model, both string catalogs, the SwiftData archive and the existing WSS router were updated. The shared Deck editor and file utilities moved from the iOS target. Tests extend the Storage and Networking packages and macOS XCTest. Package dependency direction and the platform targets remain compatible.

## Ownership, revisions and security

Studio owns the committed Mac revision. Local writes compare the stored sequence and base document in the same transaction. A rejected update preserves the saved Deck and its revision. Desktop sync consists of a bounded read of one published copy. It gives the iOS user an explicit import decision and fresh local Deck, button and binding IDs. The import is independent of any pre-existing Deck with the same name.

The WSS request uses the existing pinned and authenticated session. The Agent checks current trust, connection and the separate Studio grant. Publishing another revision invalidates prior grants. Only Deck content and its referenced images are shared, with action configurations removed and action bindings disabled. Keychain, provider credentials, OS permissions, plugin grants and device trust remain local. Preview uses a render-only view.

English and Vietnamese strings cover the core Studio interface. Canvas cells have accessible labels and identifiers. Manual VoiceOver coverage is open.

## Verification

Manifest checks, resolution, builds and tests completed for all eight packages. The final package suite passed 141 tests, including the authenticated TLS loopback with the new request, separated metadata and Studio grants, denial after revocation, and recovery of a conflicting draft as a separate Deck. The local performance test measured 205.57 ms for 100 in-memory comparisons of a 1,024-cell Deck. It excludes persistence, rendering and networking.

The iOS and Mac Agent/Studio builds succeeded in Debug and Release. SwiftLint and SwiftFormat passed over 230 Swift files. The iPhone simulator passed 16 unit tests and all 11 UI tests. macOS passed nine unit tests, with the optional Calculator check skipped, and all three Agent UI regressions. The Studio UI test passed on the final build. It created a Profile and Deck, edited a button, checked autosave, opened device preview, confirmed the Agent was still running after closing Studio, then relaunched the app and verified the button persisted.

- [macOS Deck editor and inspector](Studio/Screenshots/macos-deck-editor.png)
- [Device preview](Studio/Screenshots/macos-device-preview.png)

The generic iOS device target built without signing. Xcode reported the physical iPhone unavailable, so LAN transfer between two devices remains unverified. To test it in the existing development/staging control mode, connect a trusted iPhone, open **Studio → Devices**, publish the saved Deck and enable its session download grant. Then select **Settings → Download Studio Deck** on iOS and inspect the copy before importing. For larger Decks, use file export.

## Remaining scope and Phase 15

The desktop authoring core and one-way authorized Deck transfer are implemented. Full Phase 14 acceptance remains open. Bidirectional configuration sync, remote patch writes, three-way merge, asset chunking, complete profile/workspace interchange, full nested Macro editing, provider credential editor, native plugin lifecycle management, cross-application clipboard and live physical-device testing remain open. Preserve single-owner revision checks and separate configuration permissions when extending LAN sync.

- [Studio architecture and usage](Studio/README.md)
- [Synchronization protocol](Studio/SYNCHRONIZATION_PROTOCOL.md)
