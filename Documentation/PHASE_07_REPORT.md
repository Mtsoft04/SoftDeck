# SoftDeck Phase 07 · WebSocket communication

## Status

Phase 07 is available for opt-in, read-only use in Development and Staging. The full release definition of done depends on physical and signed verification. Release remains disabled at both composition roots pending signed Keychain, LAN, and physical-device verification. No remote action handler is registered on the network path.

## Repository audit and compatibility

The audit covered the workspace, both application targets, all eight local Swift packages, configuration and privacy resources, Phase 01–06 reports, protocol and transport contracts, device and certificate identity, pairing and trust storage, Agent service lifecycle, application and capability catalogs, dependency injection, and test targets. Both apps built before changes. The existing pairing listener continues to use its original service and protocol alongside a distinct control listener. Old app and package entry points remain present. The Git repository was on an unborn branch with the workspace files untracked, so no tracked baseline diff was available.

## Implemented architecture

- [Server](Networking/WEBSOCKET_SERVER.md) and [client](Networking/WEBSOCKET_CLIENT.md) use Apple Network.framework. DNS-SD resolves the selected Agent to a WSS URL because the RFC 6455 HTTP upgrade needs a URL target in this adapter. The resolved name carries no authentication weight.
- [WebSocket architecture](Networking/WEBSOCKET_ARCHITECTURE.md) and [session authentication](Security/SESSION_AUTHENTICATION.md) describe TLS 1.3, exact certificate pinning, role-specific proof, fresh channel binding, and trust revalidation.
- [Protocol reference](Networking/PROTOCOL_REFERENCE.md), [envelope](Networking/MESSAGE_ENVELOPE.md), and [routing](Networking/MESSAGE_ROUTING.md) describe the exact v1 payload shapes, methods, event, and fail-closed paths. [Authorization](Security/AUTHORIZATION_POLICY.md) explains the read allowlist and local metadata consent.
- [Request correlation](Networking/REQUEST_RESPONSE.md), [resource bounds](Networking/MESSAGE_QUEUE.md), and [sessions](Networking/SESSION_MANAGEMENT.md) cover deadlines, duplicate IDs, concurrent admissions, independent clients, and revocation. The Agent starts/stops its listener explicitly.
- [Connection states](Networking/CONNECTION_STATE_MACHINE.md), [heartbeat](Networking/HEARTBEAT.md), and [reconnect policy](Networking/RECONNECTION.md) describe readiness, Pong timing, and optional retries. iOS disconnects in the background and can reauthenticate on return.
- [Synchronization](Networking/SYNCHRONIZATION.md) and [events](Networking/EVENT_SYSTEM.md) explain summary snapshots, revisions, gap recovery, bounded inventory paging, and in-process stale caches.
- [Diagnostics](Networking/NETWORK_DIAGNOSTICS.md) and [threat model](Security/NETWORK_THREAT_MODEL.md) describe operator controls, sanitized errors, and residual risk.

## Files and layout

```text
Apps/
  SoftDeck-iOS/
    Features/{Devices,Home,Library,Navigation,Settings}/
    Resources/
    Tests/UI/
  SoftDeck-macOS/
    App/
    Features/{Dashboard,Settings,Status}/
    Resources/
    Tests/UI/
Packages/
  SoftDeckNetworking/
    Sources/SoftDeckNetworking/
    Tests/SoftDeckNetworkingTests/
  SoftDeckSecurity/Sources/SoftDeckSecurity/
Documentation/
  Networking/
  Security/
```

New Swift files are `MobileControlView.swift`, `AgentControlView.swift`, `WebSocketTransport.swift`, `ControlAuthentication.swift`, `ControlClient.swift`, `ControlDiscovery.swift`, `ControlProtocol.swift`, `ControlRequests.swift`, `ControlServer.swift`, `ControlSessions.swift`, `ControlTests.swift`, and `ControlWebSocketTests.swift`. Existing app entry points, navigation, home, devices, library, Agent status and lifecycle, pairing screens, bundled privacy strings, Info.plists, Xcode source membership, and UI suites were updated. Shared changes reuse TLS construction in `PairingTLS.swift`, the test identity loader in `PairingTests.swift`, and live trust lookup in `PairingTrustStore.swift`. The protocol test fixture is `control-ping-v1.json`. No package or third-party dependency was added.

| Area | Existing files updated |
| --- | --- |
| iOS | `DevicesView.swift`, `HomeModel.swift`, `HomeView.swift`, `LibraryModel.swift`, `AppRootView.swift`, `SettingsView.swift`, `SoftDeckUITests.swift` |
| Agent | `AgentAppDelegate.swift`, `AgentDashboard.swift`, `AgentPairingView.swift`, `AgentSettingsView.swift`, `AgentStatusModel.swift`, `AgentMenuTests.swift` |
| Project resources | Both `project.pbxproj`, `Info.plist`, `InfoPlist.xcstrings`, and `Localizable.xcstrings` files |
| Indexes | `README.md`, `Documentation/ROADMAP.md`, `Documentation/Networking/README.md`, and the screenshot index |

## Verification

| Check | Result |
| --- | --- |
| Shared packages | Eight manifests validated and resolved. All eight packages built. The dependency graph is acyclic. |
| Swift Testing | 73 package tests passed, including 28 networking tests. Phase 07 added 13 cases. |
| Native TLS integration | Both Phase 07 loopback cases passed. The positive case verifies TLS, WSS negotiation, two-way proof, initial sync, correlation, native Ping/Pong, metadata denial and acknowledged disconnect. The negative case rejects a wrong pin before any application exchange. Both passed five subsequent runs. The Phase 06 TLS pairing case also passed. |
| Deterministic Phase 07 coverage | JSON fixture and invalid envelopes, unsupported protocol, plaintext rejection, unpaired and pre-authenticated request rejection, replay across roles or transports, event allowlist and revisions, session caps and revocation, timeout and cancellation, correlation and retry bounds. |
| iPhone 17 Simulator | 9 application unit tests and 7 UI tests passed. The UI suite covers connectivity presentation, existing pairing validation and unavailable deck actions. |
| iPad Pro Simulator | The focused Devices and unavailable-action UI test passed. |
| macOS Agent | 8 unit tests and 3 UI tests passed. The first UI attempt timed out while enabling automation. A serial retry completed the suite, including the session list and service control checks. |
| Configurations | Debug, Staging and Release built for both app targets with local signing settings. |
| Code quality | SwiftLint and SwiftFormat passed on 160 Swift files. Xcode uses Swift 6 with complete strict concurrency. No Swift concurrency diagnostics appeared. |
| Privacy and source review | Both Debug bundles contain the old pairing and new control Bonjour types and an updated Local Network explanation. English and Vietnamese catalogs parsed. Camera privacy remains iOS-only. No project entitlement file was added. The changed code and whitespace were reviewed and the credential signature scan found no protected material. |
| Physical verification | Xcode listed simulators only. Signed device trust, network consent and end-to-end LAN pairing, discovery and reconnect remain unverified. |

[UI screenshots](Networking/Screenshots/README.md) capture the disconnected surfaces. The simulator warning in the iPhone screenshot comes from the unsigned test build's Keychain access. Test certificates and their private keys stayed outside the workspace. Loopback tests are functional evidence. Field RTT, throughput, real discovery timings and energy usage were not measured.

## Manual configuration and physical verification

Use a Development or Staging build. Keep the existing per-Mac Phase 06 certificate and key installed in Keychain and ensure the iPhone or iPad already trusts that identity. Open Devices on the Agent and enable Control Service. Keep both devices on the same allowed LAN with Local Network permissions. On the phone or tablet, open the trusted Agent entry and choose Connect. Metadata sharing is optional and disabled initially. Start with a single signed device and verify discovery, sync, permissions, interruption and recovery, explicit disconnect, revocation, and Agent shutdown. Repeat with concurrent clients and after certificate rotation. See [Phase 06 provisioning and test report](PHASE_06_REPORT.md).

## Limitations and Phase 08 handoff

Aggregate revisions replace the bounded summary. Application inventories are fetched through a separate paged method. The iOS summary cache is process-local. The app tests exercise the local UI shell and network-offline states. Physical LAN, signed Keychain access, interactive privacy prompts, certificate expiry and rotation on hardware, and automatic reconnection after real outages still require evidence. The automated tests exercise the routing, proof and socket boundaries. They do not exhaust network flooding, slow-client isolation, full server restart, simultaneous native clients, or every UI authentication and recovery transition. Agent stop cancels the listener and sockets. A peer-initiated disconnect follows the acknowledged WebSocket close flow. No LAN throughput, device RTT, or battery benchmarks are reported.

Before wiring Phase 08 commands, verify the release gates on hardware and complete the missing fault-injection scenarios. Add a versioned action authorization policy with explicit grants, per-action validation, and independent tests before exposing an execution handler.
