# Phase 05 — macOS Desktop Agent

## Audit and compatibility

The audit inventoried 238 project files and covered the existing workspace, app targets, eight Swift packages, signing and deployment settings, Phase 01–04 reports, shared domain and security contracts, the iOS shell, macOS status item and previous tests. Both app targets built before changes. The initial test pipeline verified 51 shared tests and 9 iOS unit and 6 iOS UI tests. The original macOS test run reached a source tree already being edited, so its compilation result was excluded as baseline evidence. The worktree had all project content untracked on an unborn main branch.

The implementation replaces the placeholder Agent status coordinator with a local lifecycle and maintains the native status menu, separate Settings scene and Debug gallery. No iOS app or shared package source was changed. The Agent still uses the Phase 02 device, transport, result and security contracts. macOS 14 and Swift 6 complete checking remain the deployment and concurrency settings.

## Features and implementation

The Dashboard is a native resizable window with Overview, Devices, Applications, Permissions, Capabilities, Diagnostics, Logs and Settings. The status menu opens the single window at a selected destination. Native Settings provides confirmed edits, actual login registration and Dock policy. The Dashboard displays service-backed data and the menu distinguishes local lifecycle from connected-device count.

| Service | Implemented behavior |
| --- | --- |
| Bootstrap and identity | Validated v1 UserDefaults record, UUID, creation timestamp, version metadata, recoverable load errors |
| Lifecycle | Idempotent operation, startup ordering, reverse cleanup, cancellation and optional-service degradation |
| Application registry | Actor-based scan of bounded standard folders, Bundle metadata, stable local identity, deterministic duplicate lookup, search |
| Running-state monitor | NSWorkspace initial snapshot and launch, termination and activation notifications, released on Stop |
| Permissions | Non-prompting checks, truthful Boolean mapping, explicit native Accessibility/Screen Recording requests, target-specific Automation contract |
| Capabilities | Local application discovery, explicit planned actions and permission dependencies, live filters |
| Device and connection | Empty repository and Unknown trust, disconnected service and typed unavailable operations |
| Action execution | Phase 02 registry and explicit default-deny authorization, with no production handlers |
| Settings and login | Validated name, theme, Dock, severity and retention preferences, SMAppService registration status |
| Diagnostics and logs | Fixed sanitized health report, typed OSLog events, bounded local viewer, clipboard on explicit action |
| Localization | Native English and Vietnamese String Catalog for Agent screens and accessibility labels |

The diagrams record dependencies, lifecycle, permission flow, capability mapping, and the planned authorized execution path. [Architecture](macOS/AGENT_ARCHITECTURE.md), [Lifecycle](macOS/AGENT_LIFECYCLE.md), [Permissions](macOS/PERMISSION_MANAGER.md), [Capabilities](macOS/CAPABILITY_REGISTRY.md), [Security](macOS/SECURITY.md)

## File and directory inventory

```text
Apps/SoftDeck-macOS/
  App/                     AgentAppDelegate, SoftDeckAgentApp
  Configuration/           AgentDependencies, AgentPreferences
  Features/Dashboard/      AgentDashboard, AgentServiceViews
  Features/Status/         AgentMenu, AgentStatusModel
  Features/Settings/       AgentSettingsView
  Services/                LocalAgentLifecycle, ApplicationRegistryService,
                           AgentPermissions, AgentCapabilities, AgentDiagnostics
  Resources/               Localizable.xcstrings, PrivacyInfo.xcprivacy
  Tests/                   AgentStatusModelTests, AgentMenuTests
  SoftDeck-macOS.xcodeproj/project.pbxproj
Documentation/macOS/       Agent documentation
```

Created sources are AgentPreferences, AgentDashboard, AgentServiceViews, ApplicationRegistryService, AgentPermissions, AgentCapabilities and AgentDiagnostics. Existing app, composition, status, settings, lifecycle and test files were updated. The Xcode project registers the new Swift sources and resources. The top-level README and roadmap link to the macOS guides.

## Persistence, signing and privacy

Preferences include no credentials or hardware identity. The actual login registration is owned by macOS. Application metadata, log entries and diagnostics stay local. The user can copy only fixed redacted diagnostics and selected Agent-owned log entries. Release login management, permission UI and Dock control use public macOS APIs. No new entitlement, credentials, listener, capture API or automatic registration was introduced.

The target retains bundle ID com.softmanh.softdeck.agent, automatic signing configuration and existing agent activation settings. Local verification uses ad-hoc signing. The local Release verification artifact reported the Xcode-injected get-task-allow entitlement and no team identifier. Treat this artifact as a local build only. App Sandbox, Hardened Runtime for distribution, Developer ID, notarization and App Store eligibility require separate review and verification. [Local persistence](macOS/LOCAL_PERSISTENCE.md), [Launch at login](macOS/LAUNCH_AT_LOGIN.md), [Distribution](macOS/DISTRIBUTION.md)

## Build and verification

Verification used Xcode 27.1, Swift 6.4 and macOS 27.0.1. The iOS tests ran on the iPhone 17 simulator with iOS 27.0.

| Check | Result |
| --- | --- |
| SwiftPM manifests, dependency resolution and shared builds | All eight packages passed |
| Shared package tests | 51 passed |
| macOS Agent build | Debug and universal Release passed with local signing |
| iOS regression | Build passed. The baseline test run passed 9 unit and 6 UI tests. |
| macOS Swift Testing | 8 passed, 4 isolated and 4 integration scenarios |
| macOS XCTest UI | 3 passed covering the status menu, Dashboard, Calculator discovery, lifecycle, filters, Settings persistence, Diagnostics, Logs and Vietnamese permissions |
| SwiftLint and SwiftFormat | Zero violations and zero formatting changes across 137 Swift files |
| Strict concurrency | No Agent or shared package warnings or errors for actor isolation or Sendable constraints |
| Resources, signing and local security | EN and VI strings and privacy manifest shipped in the local Release bundle. Debug gallery and test-store identifiers were absent. The observed Agent process had no listening TCP socket. |
| Worktree and privacy | Whitespace and documentation link checks passed. The Agent source contained no matching credential signatures. |

An XCTest runner built inside the Documents workspace produced a system access prompt during an earlier run. Moving the runner to /private/tmp provided a passing suite and clean captures without accepting that request. An earlier menu query matched the system Settings item. The status menu uses the dedicated Open Settings label.

## UI evidence and performance

The Dashboard observed 103 installed applications on this host. A single two-second sample of the Debug Agent recorded a 29.8 MB physical footprint with a 30.3 MB peak. A coincident process snapshot reported 0.0% CPU. These observations are specific to this host and test run. [Agent window screenshots](macOS/Screenshots/README.md)

## Manual verification and limitations

Grant Accessibility or Screen Recording only on a test machine when ready to verify the native consent paths. Test login registration, approval, disabling and relaunch at the next login using a stable signed app in Applications. Run a hardware keyboard and VoiceOver pass. Verify Dock toggling under both activation policies, window resizing, macOS 14 behavior and direct distribution security before release. No global permissions or login items were changed during verification.

Application discovery is bounded and can omit inaccessible installs or apps outside the configured roots. The process tracks the current running set and retains no activity history. Device metadata persistence for paired devices and real credentials are deferred. The capture, application execution and network services remain unavailable.

## Phase 05 status

The local Agent build, automated checks, documentation and UI evidence are complete. User-approved login registration, permission consent and signed distribution remain manual checks.

## Phase 06 handoff

Use the isolated Agent identity as descriptive metadata for discovery and pairing. Verify transport integrity, replay resistance and user-confirmed trust before populating the known-device repository. Keep action execution explicitly denied until authorization and handler controls are complete.
