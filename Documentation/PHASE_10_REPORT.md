# SoftDeck Phase 10 · Profiles, Decks, Folders and Intelligent Switching

## Audit and compatibility

The audit covered the Phase 01–09 reports, both app schemes and target configurations, all eight package manifests, the SwiftData archive, profile and deck use cases, Phase 09 draft and file paths, design-system components, navigation, Agent control and application-registry code, and existing test fixtures. Both Debug builds passed before implementation. Git has an unborn branch and untracked working tree, so review compared the touched sources and project files directly.

The previous archive had no folder ownership, per-profile deck history or switching preferences. The authenticated snapshot already supported an optional metadata flow and revisioned events. The implementation extends those boundaries without changing the SwiftData schema, deployment targets, package graph or stored Profile, Deck and Button IDs.

## Implementation

- Profiles support creation, metadata editing, reordering, enabling, disabling, defaults, favorites, recent history, duplication, search and portable import and export.
- Deck management opens the Phase 09 editor, sets root and default Decks and supports deletion and transfer. A transfer checks incoming and outgoing references and preserves existing IDs when allowed.
- Nested Folders use a single associated Deck of the same Profile. A transaction preserves or removes subtrees on explicit request and rejects cycles, excessive depth, cross-profile parents and bad ownership. Dashboard breadcrumbs, Home, Back, child folders and editor-configured local actions resolve typed destinations.
- SwiftUI quick switching supports search, favorites, recent Profiles and a management shortcut. Global search covers Profile metadata, Decks, Folders and button titles.
- Automatic switching uses current authenticated Agent context, exact bundle matching, deterministic priority, device defaults, a persistent manual lock and editor and fullscreen guards. The Mac’s per-session grant starts disabled. The mobile cache strips the active app field.
- Profile files are versioned, bounded and previewed. Import makes a new Profile, remaps internal references and uses the existing image safety checks. Files carry only portable settings.

## Source inventory

```text
Apps/SoftDeck-iOS/Features/
  Library/WorkspaceNavigation.swift              Selection, folder navigation and templates
  Library/LibraryModel.swift                     Library state and execution boundary
  Library/ProfilesView.swift                     Manager, profile detail and import preview
  Library/LibraryEditors.swift                   Profile, folder and mapping editors
  Home/HomeView.swift                            Breadcrumbs and quick switcher
  DeckEditor/                                    Local action picker and profile file handling
  Devices/MobileControlView.swift                Session-scoped context and installed app picker source
  Navigation/AppRootView.swift                   Debounced switching coordination
  Settings/SettingsView.swift                    Switching settings entry
Apps/SoftDeck-macOS/Features/Dashboard/
  AgentControlView.swift                         Activation observer and per-session grant
Packages/
  SoftDeckModels/Sources/SoftDeckModels/Workspace.swift
  SoftDeckStorage/Sources/SoftDeckStorage/WorkspaceRecords.swift
  SoftDeckStorage/Sources/SoftDeckStorage/ProfileDocument.swift
  SoftDeckStorage/Tests/SoftDeckStorageTests/WorkspaceTests.swift
Documentation/Profiles/
```

Archive and storage adapter files, the control snapshot and server, the iOS project and document types, both localization catalogs, the iOS UI suite and networking tests were updated in place. The [profile guide](Profiles/README.md) indexes the implementation documents.

## Verification

Shared package manifest, resolution, build and test verification passed for all eight packages. The suite ran 94 tests, including 31 networking tests and 23 storage tests. The TLS loopback verifies the authenticated snapshot with context off, on and off again and retains the earlier audio and pin validation. The V1 compatibility test removes the new archive field, decodes the old shape and checks selection and entity IDs. On-disk reopen checks folder and workspace preferences.

Both application targets build in Debug and Release. The final iPhone Simulator run passed 15 unit tests and all eight UI tests, including the Phase 09 editor and relaunch regression. The folder workflow also passed on iPad Simulator. The successful runs were sequential after simultaneous XCTest sessions stalled during setup. The macOS suite passed nine unit tests with the optional Calculator test skipped and passed all three UI tests on retry. SwiftLint and SwiftFormat report zero violations for 177 Swift files. The final builds emitted no strict Swift concurrency diagnostics.

Debug package benchmark on the development Mac measured 3.83 ms for 100 summary reads of one Profile with 17 Decks, including 16 Folders. This is a cached repository read measurement. Rendering, device round-trip latency and performance with large on-disk user libraries remain unmeasured.

## Simulator screenshots

- [iPhone folder breadcrumb](Profiles/Screenshots/iphone-folder.png)
- [iPad folder breadcrumb](Profiles/Screenshots/ipad-folder.png)

## Device setup and remaining coverage

For application switching in a development or staging configuration, connect an already trusted Agent, enable **Share active app for this session** in the Mac’s current session, and enable **Automatic Switching** on iOS. Open the same sheet from **Settings** or **Profiles → More** to configure rules. Installed apps appear when the Agent allows metadata sharing. Each new connection has to receive its own active application grant.

The previous physical iPhone was unavailable during Phase 10 verification. A physical iPad was unavailable. Live AppKit activation over the production device pair, the Photos and Files UI round trip, manual keyboard and VoiceOver coverage, and real Mac action execution after new Profile selection remain open.

## Completion and Phase 11 handoff

The core workspace, folder and authenticated switching paths are implemented. Remaining requirements include a Profile card grid, timed override, advanced per-device rule and Deck editing, rule conflict warnings, additional local navigation commands, folder appearance and ordering controls, and fully authored hierarchical templates. The core library discipline and authenticated execution boundary remain the appropriate starting points for Macro work. Preserve both when implementing Phase 11.
