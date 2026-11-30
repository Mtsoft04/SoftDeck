# SoftDeck Phase 11 · Macro and automation engine

## Repository audit and runtime placement

The audit reviewed Phase 01–10, both Xcode app targets, all eight Swift package manifests, the old MacroDefinition and repository, graph validation, the Phase 08 registry and authorization path, the authenticated control protocol, Phase 09 deck drafts, Phase 10 navigation, app-context handling and portable profile files. Both apps built before implementation. The prior Phase 10 package and application test results verified the baseline regressions. Git contained an unborn branch and untracked working tree, so the review inspected the touched sources and targets directly.

The existing SwiftData archive lacked durable Macro definitions and history. The direct iOS control path dispatches four typed audio operations through the authenticated session, and the Agent applies its session-scoped grant for each operation. The runtime runs in the iOS foreground and uses that route alongside local Phase 10 navigation. No independent action engine or networking transport was added. Macro tests also exposed a preexisting Home binding identifier that failed the three-component validation. The constructor now emits a valid identifier and the decoder recognizes both spellings.

## Implemented behavior

- The Macro Manager creates, edits, searches, filters favorites, duplicates, exports and deletes definitions. The builder supports typed editing, nested step lists, context-menu reorder, enabling and disabling, bounded undo and redo, and optimistic revision checks. Deck Edit binds a Macro by ID.
- The compiler captures the root and reachable revisions and validates the dependency graph and action allowlist. The runtime supports delay, action, variable assignment, conditional branches, fixed and conditional loops, bounded pure parallel branches, nested macros, wait-until, an in-app checkpoint message and stop.
- The iOS coordinator queues explicit foreground runs, rejects duplicates, expires stale queued work and pins any remote work to the authenticated session selected at admission. Lost sessions or backgrounding interrupt queued and active work. Already dispatched audio can report an unknown outcome.
- State and history distinguish success, failure, partial success, cancellation, timeout, interruption and unknown result. Simulation does not invoke real callbacks and records no live history. Typed progress includes execution IDs, step IDs and sequence counters.
- The SwiftData V1 archive adds optional Macro and history fields. Existing library records, IDs and assets remain readable. Deletion refuses live or referenced macros and removes matching Deck bindings in the same transaction. Imported files are bounded, redacted, previewed and disabled by default.

## Source inventory

```text
Apps/SoftDeck-iOS/Features/Macros/
  MacroController.swift      Foreground FIFO, session pinning and dispatch adapters
  MacroBuilder.swift         Draft editor and nested step controls
  MacroStepDraft.swift       Typed step forms and navigation destinations
  MacroManager.swift         Run, monitor, history and portable files
Packages/
  SoftDeckModels/            Macro domain, expression tree and shared graph validator
  SoftDeckCore/              Plan compiler, runtime, interoperability and runtime tests
  SoftDeckStorage/           SwiftData repository, history, archive and storage tests
Documentation/Macros/
```

| Area | Created or moved | Updated |
| --- | --- | --- |
| iOS | `MacroBuilder.swift`, `MacroController.swift`, `MacroManager.swift`, `MacroStepDraft.swift` | `AppBootstrapper.swift`, `AppDependencies.swift`, `DeckButtonInspector.swift`, `DeckEditorWorkspace.swift`, `HomeView.swift`, `LibraryModel.swift`, `AppNavigation.swift`, `AppRootView.swift`, `SettingsView.swift`, `Info.plist`, `Localizable.xcstrings`, Xcode project, `HomeModelTests.swift`, `SoftDeckUITests.swift` |
| Models | `MacroValues.swift`; `MacroGraph.swift` moved from SoftDeckStorage | `Macros.swift`, `ActionDomain.swift`, `VersionsAndPolicies.swift`, `Workspace.swift` |
| Core | `MacroPlan.swift`, `MacroRuntime.swift`, `MacroInterchange.swift`, `MacroRuntimeTests.swift` | |
| Storage | `MacroRecords.swift`, `MacroStoreTests.swift` | `LibraryArchive.swift`, `SwiftDataLibrary.swift` |
| Documentation | [Macro guides](Macros/README.md), this report and the simulator screenshots | Root README, [architecture index](ARCHITECTURE.md), [Phase 10 navigation](Profiles/NAVIGATION_ACTIONS.md) |

The package dependency direction and deployment targets remain compatible.

## Execution and data contracts

| Area | Phase 11 behavior |
| --- | --- |
| Definition and plan | A versioned `MacroDefinition` owns ordered typed steps, metadata, variable defaults and an optimistic revision. The compiler captures dependency revisions and rejects cycles, invalid targets and out-of-budget plans. |
| Conditions and variables | Expressions compare typed string, integer and boolean values. Loops have iteration limits and expose a read-only index. Nested Macros use separate variable scopes. |
| Parallel work and resources | One foreground run owns dispatch. Parallel groups accept up to four pure branches, each with isolated variables. Audio runs sequentially with pacing under the existing Agent rate limit. |
| Triggers and queue | The Manager and explicitly bound Deck buttons submit jobs. One run is active, with up to 20 waiting in FIFO order. Duplicates are rejected and queued work expires after 60 seconds. |
| Deadline and cancellation | Root and nested deadlines cap execution. The runtime supports bounded retry for safe reads only. Disconnect, target changes, editor opening and backgrounding stop affected work. A dispatched request that loses its reply can finish with an unknown outcome. |
| WebSocket and Agent | Audio uses the current authenticated request, capability and session grant. The existing protocol and Agent implementation are unchanged. Local navigation uses the Phase 10 path. |
| Durable history and files | History retains status, timing and counts for up to 30 days or 1,000 records. Portable JSON is capped at 512 KiB. Import validates and previews a disabled copy with fresh IDs. |

## Security, privacy and accessibility

Unknown, invalid and unauthorized actions fail closed. Session identity is checked before each remote call. The engine never retries audio or other effects. Dry Run cannot dispatch an action or publish a notification. History excludes action parameters and variable values, and portable files redact executable free text and exclude device-specific references. The iOS presentation uses native controls, named actions and a combined accessible status. English and Vietnamese catalogs share the same keys. Manual VoiceOver, Switch Control and full accessibility-size coverage remain open.

## Verification and performance

All eight Swift packages passed manifest, resolution, build and test checks. The suite passed 108 tests, including the existing authenticated TLS and audio coverage and new Macro runtime, security, file validation and persistence tests. The runtime benchmark on the development Mac took 2.85 ms for 50 local simulated workflows of 11 counted steps each. This measures cached in-memory runtime work with no network, file I/O or screen rendering.

Both app targets built in Debug and Release. The iPhone simulator passed 16 unit tests and all nine UI tests, including the eight regression tests. The Macro UI flow also passed on iPad simulator. It creates a Macro, checks Dry Run, assigns the Macro to a Deck tile, taps it, and verifies the live execution monitor reports success. The Mac suite passed nine unit tests and three UI tests, with the optional Calculator check skipped. SwiftLint and SwiftFormat passed over 188 Swift files. Both Xcode projects and the iOS app plist passed `plutil` validation. The final application build and regression logs contained no strict concurrency diagnostics.

- [iPhone Dry Run result](Macros/Screenshots/iphone-dry-run.png)
- [iPhone execution result after Deck trigger](Macros/Screenshots/iphone-deck-run.png)
- [iPad execution result after Deck trigger](Macros/Screenshots/ipad-deck-run.png)

## Configuration and hardware

Open **Settings → Macros** on iOS. Edit a Deck button and choose **Run Macro** to trigger a saved definition. A remote audio step requires a trusted connected Agent and the existing explicit audio grant for the current Mac session. The app shows the run target and outcome in the Macro monitor. Development or staging is required for the existing authenticated control service.

Xcode reported the physical iPhone unavailable. Live remote Macro execution, physical relaunch and device switching were not verified in this phase. The package loopback tests exercise the existing authorization and communication path.

## Remaining scope and Phase 12 handoff

Phase 11 implements the runtime and the user-facing core. Full acceptance remains open. Remaining work includes variable-to-action parameters beyond existing typed bindings, richer operand types and forms, safe merging of parallel outputs, configurable queue policies, advanced step timeout policy, debugger stepping and fault injection, more templates, cross-file dependencies, detailed step history, adaptive multi-column presentation, cross-window lifecycle coverage, and live device verification. Per-step correlation remains local and audio continues using the existing authenticated request correlation.

Preserve the typed runtime limits, terminal unknown-outcome semantics and per-action authorization when introducing additional actions or automation features.

[Macro architecture and usage](Macros/README.md)
