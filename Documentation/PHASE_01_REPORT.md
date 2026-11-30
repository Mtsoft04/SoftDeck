# Phase 01 implementation report

**Status: complete for local Phase 01 verification.** Hosted CI and signed-device checks remain unverified.

## Environment audit

Local verification used the following toolchain on 28 November 2026.

| Component | Observed |
| --- | --- |
| macOS | 27.0.1 (26A434), Apple silicon |
| Xcode | 27.1 (27A9275), selected from `/Applications/Xcode.app` |
| Swift | Apple Swift 6.4 |
| App SDKs | iOS 27.1, iOS Simulator 27.1, macOS 27.0 |
| Other installed SDKs | DriverKit, tvOS, visionOS and watchOS 27.0 |
| Available iOS simulator runtime | iOS 27.0 |
| Available simulator devices | iPhone 17, iPad Pro 13-inch and 11-inch (M5), iPad mini (A17 Pro), iPad Air 13-inch and 11-inch (M4), iPad (A16) |
| Git | 2.54.0 (Apple Git-157) |
| Homebrew | 7.0.17 |
| SwiftLint | 0.65.1 |
| SwiftFormat | 0.64.7 |

The command sandbox blocked CoreSimulator access. Verification ran with local access to CoreSimulator and Xcode services. All tools required for the local verification were present. No global tool settings were changed.

## Implemented features and files

The starting workspace, project and xcconfig files were empty stubs. Phase 01 populated those and created the following files. The complete directory layout is in [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md).

| Path | Changes |
| --- | --- |
| `SoftDeck.xcworkspace/` and the two `*.xcodeproj/` bundles | Portable project references, native target recipes and shared schemes |
| `Apps/SoftDeck-iOS/` | SwiftUI entry point, injected configuration and connection state, home screen, native launch metadata and color asset, Swift Testing unit test and XCTest UI test |
| `Apps/SoftDeck-macOS/` | SwiftUI menu bar and Settings, AppKit lifecycle, local start and stop service, unit and UI coverage |
| `Packages/SoftDeck{Core,Models,Networking,DesignSystem,Security,Actions,Storage,Utilities}/` | Eight local SwiftPM manifests, sources and Swift Testing targets |
| `Config/{Base,Debug,Staging,Release}.xcconfig` | Swift 6 strict concurrency, app identities, version, environment, logging thresholds, diagnostic flag and local overrides |
| `.gitignore`, `.swiftlint.yml`, `.swiftformat` | Local artifacts and credential exclusions, lint configuration and format configuration |
| `Scripts/`, `.github/workflows/ci.yml` | Executable local verification scripts and GitHub Actions workflow |
| `README.md`, `CHANGELOG.md`, `Documentation/` | Setup, architecture, source tree, coding standards, security, roadmap and implementation report |

Both apps own their dependency composition and SwiftUI state. Shared models use Codable and Sendable where appropriate. The packages for transport, security, actions and storage define contracts. An offline provider supplies real disconnected state, and the Agent reports its local process lifecycle with zero connected devices. See [ARCHITECTURE.md](ARCHITECTURE.md) for dependencies and provisional model boundaries.

## Verification

| Check | Local result |
| --- | --- |
| Workspace | Opened in Xcode and displayed both projects. `xcodebuild -list` resolved the app-linked packages and found both shared schemes. |
| SwiftPM | Parsed, resolved and built all eight manifests. Nine Swift Testing tests passed. |
| iOS Simulator build | Debug, Staging and Release passed. |
| macOS build | Debug, Staging and Release passed. |
| iPhone 17 (iOS 27.0) | One Swift Testing unit test and one XCTest UI test passed. The UI test launches the app and verifies title, disconnected state, version and environment. |
| iPad Pro 13-inch (M5), iOS 27.0 | The same unit and UI tests passed. |
| macOS unit | One Swift Testing lifecycle test passed with the app as host. |
| macOS menu bar and Settings | One XCTest UI test passed. It launched the Agent, opened its real menu bar item, checked the app title, Running status, zero connected devices and Quit, then opened Settings and checked the Start and Stop control states. |
| SwiftLint and SwiftFormat | Passed with no violations and no formatting changes required. |
| GitHub Actions | Workflow added and parsed locally. Hosted execution is unverified. |

The iPhone UI test initially queried separate static texts. SwiftUI exposed the rows as combined elements. The corrected rows declare accessibility labels and values, and the passing test queries those values.

The standalone macOS XCTest runner was blocked when DerivedData used the symlinked `/tmp` path. It ran from the workspace build directory with ad-hoc signing and no security setting changes. A separate Xcode Devices window intercepted clicks on the Settings buttons during an earlier run. The passing UI test verifies menu navigation and control availability, and the unit test exercises the lifecycle transitions.

The processed Staging and Release app bundles contained the configured environment, log level, diagnostics flag and version on both platforms.

## Security and manual configuration

Phase 01 records only fixed OSLog events and contains no network listener, action execution, user credentials or signing secrets. Local verification and GitHub Actions use simulator builds and ad-hoc macOS builds without production signing credentials. Configure your Apple account, Developer Team and owned bundle identifiers before physical-device or distribution builds. See [DEVELOPMENT_SETUP.md](DEVELOPMENT_SETUP.md) and [SECURITY_GUIDELINES.md](SECURITY_GUIDELINES.md).

## Limitations and Phase 02

The release icon, physical-device signing, and runtime checks on the minimum supported OS versions were outside local verification. SwiftData, Network.framework and Keychain Services adapters are planned behind the existing interfaces. Pairing and remote actions are outside Phase 01. After Phase 01 verification, begin with the user-confirmed pairing flow, a versioned protocol specification and trust boundaries. See [ROADMAP.md](ROADMAP.md).
