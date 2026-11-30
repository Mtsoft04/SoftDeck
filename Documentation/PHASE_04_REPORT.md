# Phase 04 — iOS Application Shell

## Repository audit and baseline

Before editing, the audit inventoried 184 project files and reviewed Phase 01–03 reports, architecture and Design System documentation, the shared workspace and schemes, Xcode project settings, all eight package manifests, repository contracts and adapters, the composition roots, app entry points, and existing tests. The baseline built both apps. All 46 package tests, 3 iOS unit tests, 3 iOS UI tests, 1 macOS unit test and 1 macOS UI test passed. The repository was on an unborn `main` branch with the existing project files untracked, so there is no committed Phase 03 reference for a historical diff.

The iOS starter previously had placeholder screens and in-memory storage. Phase 04 reuses the Phase 02 model and application contracts, offline connection, OSLog and deny-by-default security composition. It extends the Phase 03 Design System through defaulted APIs. No package dependencies or macOS application source files changed.

## Implemented architecture and screens

The architecture diagrams document state ownership and navigation flow. Source additions live under the existing iOS feature folders and `SoftDeckStorage` in the shared workspace. [Application shell](iOS/APPLICATION_SHELL.md), [Navigation](iOS/NAVIGATION.md).

| Screen | Phase 04 behavior |
| --- | --- |
| Bootstrap and recovery | Branded loading, one in-flight initialization, same-store retry |
| Onboarding | Four steps, skip, persisted completion and replay |
| Deck | Active profile/deck, adaptive board, disconnected feedback, local draft editor, fullscreen |
| Profiles | List, counts, select, create, rename and confirmed deletion |
| Devices | Empty or known-device presentation and Agent setup information |
| Settings | Saved theme, deck, haptic and motion settings, version/build, language instructions |
| Debug gallery | Existing components and deck playground |

## Persistence, schema and migration

The actor-isolated SwiftData adapter stores the supported local entities and settings in a versioned archive, including action bindings. It validates entities, grid positions and ownership on load and commit. It commits the starter templates and seed marker together. A schema or archive error preserves the store for retry or recovery. The only Phase 03 preference imported is the legacy local appearance selection. Full details are in [Local persistence](iOS/LOCAL_PERSISTENCE.md).

## Directory and change inventory

```text
Apps/SoftDeck-iOS/
  App/SoftDeckApp.swift
  Configuration/
  Features/{Devices,Home,Library,Navigation,Onboarding,Settings}/
  Resources/{Assets.xcassets,Localizable.xcstrings,PrivacyInfo.xcprivacy,StarterProfiles.json}
  SoftDeck-iOS.xcodeproj/project.pbxproj
  Tests/{Unit,UI}/
Packages/
  SoftDeckCore/         stale-edit check and fixed local-operation log event
  SoftDeckDesignSystem/ grid, feedback, theme, device and profile adapters
  SoftDeckModels/       settings and deck preferences
  SoftDeckStorage/      shared integrity, SwiftData schema and DTOs, regression tests
Documentation/iOS/      shell guides and simulator evidence
```

Created iOS Swift sources are `AppBootstrapper`, `Localization`, `StarterTemplates`, `DevicesView`, `LibraryModel`, `LibraryEditors`, `ProfilesView`, `IdleTimer`, `OnboardingView` and `SettingsView`. Modified iOS sources include `SoftDeckApp`, `AppDependencies`, `HomeView`, `AppNavigation` and `AppRootView`, plus both test suites and the project configuration. Resources add an original temporary AppIcon and mark, a string catalog, local starter data and a privacy manifest.

Shared additions include `ApplicationSettings.swift`, `DeckRecords.swift`, `LibraryArchive.swift`, `SwiftDataLibrary.swift`, `SwiftDataDeckMethods.swift` and `SwiftDataLibraryTests.swift`. Modified shared files are `Device.swift`, `InMemoryRepositories.swift`, `ButtonUseCases.swift`, `AppLogger.swift`, `SDFeedback.swift`, `SDProfiles.swift`, `SDDevices.swift`, `SDTheme.swift`, `SDDeckButton.swift` and `SDGridLayout.swift`. The top-level README, changelog and roadmap link to the iOS guides.

## Security and privacy

Local data lives in the application sandbox with CloudKit disabled. Bootstrap does not start networking. The deck activation adapter rejects calls while offline and never executes the disabled bindings seeded with starter profiles. The composition retains the deny authenticator and unavailable credential store. There are no added entitlements, analytics, background services, signing assets or executable commands. Application log events use fixed messages.

The iOS privacy manifest declares local UserDefaults access with approved reason CA92.1 for the existing app-local appearance preference. It declares no tracking or collection. The local database does not store credentials. Trust establishment, TLS, replay protection, pairing and authenticated authorization remain Phase 02 contracts and future work. [Apple required reason API guidance](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest)

## Accessibility, localization and performance

The shell uses native navigation, forms and menus, plus Design System semantics and adaptive grid sizing. Connection status uses a label and icon. Fullscreen exit and editor controls have accessible names. English and Vietnamese cover the shell and its accessibility labels. Template names and user content retain their stored values. The existing Debug gallery follows its own copy.

Bootstrap opens storage off the main actor, initializes once per app session and validates library contents before presentation. The board caches stable grid positions. Tests exercise 15-, 32- and 64-slot layouts. No Instruments trace or startup benchmark was captured. Each library commit serializes the complete archive. Reloading profile counts also reads the associated deck/button collections. Consider normalized persistence and batched summary reads if profiling shows significant cost at larger library sizes.

## Build and verification

Local verification ran on Xcode 27.1 and Swift 6.4. The configured minimum deployment targets remain iOS 17 and macOS 14. The iPhone and iPad used the iOS 27.0 simulator runtime. The Agent ran on macOS 27.0.1.

| Check | Result |
| --- | --- |
| SwiftPM manifests, resolution and shared builds | All eight packages passed |
| Shared package tests | 51 passed, including 5 new SwiftData library tests and all 14 existing Design System tests |
| Debug app builds | iOS and macOS Agent passed |
| Staging and Release iOS simulator builds | Both passed. Built bundles contain the privacy manifest, starter data and Vietnamese strings. Debug gallery and test-store identifiers are absent. |
| macOS Agent tests | 1 unit and 1 UI test passed |
| iOS unit tests | 9 passed on iPhone 17 and 9 passed on iPad Pro 13-inch (M5) |
| iOS UI suite | 6 scenarios passed on iPhone 17 and 6 on iPad Pro 13-inch (M5). After the onboarding layout refinement, both onboarding checks passed again on iPhone 17, iPad Pro and iPhone 13 mini. |
| SwiftLint and SwiftFormat | No violations or formatting changes required across 130 Swift files |
| Strict concurrency | Swift 6 complete checking retained. Final builds reported no app or package concurrency diagnostics. |
| Git and privacy checks | Whitespace validation includes untracked text files. The source scan found no matching common secret signatures. |

Xcode emitted simulator SDK build-number lookup diagnostics and system accessibility bundle warnings. The Agent host emitted system linkd/AppIntents connection messages. The corrupt-store regression test also produced expected Core Data diagnostics and verified that the original file was preserved.

## Simulator screenshots

- [iPhone onboarding](iOS/Screenshots/iphone-onboarding.png)
- [iPhone onboarding with large accessibility text](iOS/Screenshots/iphone-onboarding-large-text.png)
- [iPhone deck](iOS/Screenshots/iphone-deck.png)
- [iPhone fullscreen in landscape](iOS/Screenshots/iphone-fullscreen-landscape.png)
- [iPhone Settings in Vietnamese](iOS/Screenshots/iphone-settings-vi.png)
- [iPhone Devices empty state](iOS/Screenshots/iphone-devices.png)
- [iPhone 13 mini onboarding with large accessibility text](iOS/Screenshots/iphone-mini-onboarding-large-text.png)
- [iPad deck with sidebar](iOS/Screenshots/ipad-deck.png)
- [iPad fullscreen in landscape](iOS/Screenshots/ipad-fullscreen-landscape.png)

## Manual setup and remaining coverage

Open the existing workspace and choose an installed iOS Simulator using the shared iOS scheme. Physical phones and tablets require a developer team and signing configuration. The app icon and launch mark are original temporary assets. Testers can change the app language in iOS Settings or the Xcode scheme.

The following need manual or additional runtime coverage: continuous iPad window resizing and multitasking, VoiceOver and hardware keyboard interaction, system accessibility appearance options, physical-device haptic and idle-timer behavior, deployment-floor iOS 17/macOS 14 runtimes, hosted CI and distribution signing. The app links and deploys against the existing minimum deployment targets.

## Phase 04 status

The offline shell, persistence, localization and simulator verification are complete. Manual device and assistive-technology checks are recorded above. The existing macOS Agent remains a local status app.

## Phase 05 handoff

Use the existing transport and session contracts for the next connection slice. Add deterministic session-transition tests and define the user-confirmed trust flow before enabling remote actions. Preserve the explicit unavailable UI until a usable session has authenticated. Any future SwiftData schema change should include a migration test against a version-one library.
