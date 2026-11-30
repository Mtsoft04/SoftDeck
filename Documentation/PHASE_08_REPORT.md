# SoftDeck Phase 08 · Action Execution Engine

## Status

The local macOS engine is implemented for a bounded set of application and audio operations. Phase 08 is partial. The full definition of done still requires signed physical verification and additional authorized native adapters. The phone-to-Mac audio slice below extends the original implementation.

## Phone-to-Mac audio follow-up

Development and Staging support four typed Mac audio commands from a Deck tile. Edit a tile, select **Mac audio action**, save, and tap it in normal Deck mode. The options are Volume Up, Volume Down, Mute, and Unmute. In Agent → Devices, start the Control Service, open the active iPhone session, and enable **Allow audio commands for this session**. The grant is off initially, belongs only to that session, and is removed on disconnect, revocation, or service stop.

The Agent checks the authenticated peer and the live grant again immediately before using the existing serialized local dispatcher and Core Audio adapter. It applies a per-session throttle, rejects stale frames, and correlates each outcome with the iPhone’s tap. The iPhone performs no automatic resend. Success means Core Audio accepted the request. Hardware without the required writable output property reports an unavailable command. This path carries no application path, shell command, or general-purpose parameter. Production communication stays gated.

On 2026-11-28, the signed Debug Agent on the Mac paired with the physical iPhone 14 Pro Max and displayed an active authenticated session over the local network. The Mac run used an application-scoped, provisioned Keychain group. The TLS identity lookup resolves the unique certificate to its matching private key. Hardware audio output remains a separate check requiring an explicit grant on the active session.


## Repository audit and compatibility

Reviewed the Phase 01–07 reports, both Xcode targets, eight package manifests, the existing action/domain types, registry and authorization contracts, iOS Deck, Agent lifecycle and application catalog, local OS permission status, pairing and Keychain trust, WebSocket admission and routing, storage, dependency composition and tests. Both Debug targets built before edits. The repository still had an unborn branch with the checkout untracked, so a tracked Git comparison was unavailable. Existing packages, deployment targets, pairing and WebSocket method profiles were preserved. Phase 07's report still records unsigned testing, unresolved physical LAN/Keychain evidence and unverified fault scenarios.

## Implemented execution path

```mermaid
sequenceDiagram
  participant Operator as Mac operator
  participant View as Agent Applications
  participant Queue as LocalActionDispatcher
  participant OS as AppKit or Core Audio
  Operator->>View: Select a local operation
  View->>Operator: Confirm when requesting app quit
  View->>Queue: Admit validated action UUID
  Queue->>View: Acquire the execution slot
  View->>OS: Recheck lifecycle and invoke supported API
  OS-->>Queue: Return acceptance or error
  Queue-->>View: Store sanitized terminal record
```

- **Registry and schema.** Phase 02's shared registry and `ActionDefinition` remain the authenticated-action abstraction. Authorization is checked at admission and again immediately before invoking a handler. The live Agent registry still denies remote execution. The local path accepts typed operator inputs and re-resolves application identity before dispatch. [Registry](Actions/ACTION_REGISTRY.md) · [Validation](Actions/ACTION_VALIDATION.md)
- **Native commands.** AppKit provides launch without activation, activate, hide, unhide and graceful quit for a matching locally installed app. Core Audio provides up/down, set, mute/unmute and toggle on default audio hardware with writable main output controls. An immediate read-back is labeled as an observation. Target-app settings, input synthesis, media transport, disruptive system, display, screenshot, URL, file and clipboard actions remain unavailable. [Built-in inventory](Actions/BUILT_IN_ACTIONS.md) · [Platform compatibility](Actions/PLATFORM_COMPATIBILITY.md)
- **Queue and lifecycle.** Four requests by default, one worker, FIFO and at most eight admissions when configured. The last 128 accepted IDs are guarded in process. A ten-second monotonic deadline bounds cooperative execution and can be configured up to thirty seconds. The native slot stays occupied while a submitted API call is outstanding. [Queue](Actions/ACTION_QUEUE.md) · [Idempotency](Actions/ACTION_IDEMPOTENCY.md) · [Cancellation](Actions/ACTION_CANCELLATION.md)
- **Emergency stop.** The menu and Applications panel stop admissions and cancel active work. Stop, restart and quit integrate the same gate. Local resume is explicit. A submitted OS action can have an unknown final effect. No offline or reconnect replay is scheduled.
- **Authorization and events.** Local input comes from the Agent UI, with separate confirmation to request app quit. Shared domain requested/completed events remain in process. The original Phase 07 request payloads remain compatible. The follow-up adds a session-scoped grant and four bounded audio commands. Broader per-action and per-resource grants, remote confirmation tokens, and action events remain pending. [Authorization](Security/ACTION_AUTHORIZATION.md) · [Protocol](Actions/ACTION_PROTOCOL_REFERENCE.md)
- **History and privacy.** Up to 64 terminal records persist under the Agent's existing preferences namespace. Records include an action ID, request UUID, completion timestamp, state and stable error. Values, selected application names and paths, platform error details and credentials stay out of history. Local clearing requires a confirmation. [History](Actions/ACTION_HISTORY.md) · [Threat model](Security/ACTION_THREAT_MODEL.md)

## Files

| Area | Created or updated |
| --- | --- |
| `Packages/SoftDeckActions` | New `LocalActionDispatcher.swift` and `LocalActionDispatcherTests.swift`. Updated `ActionRegistry.swift` and `ActionRegistryTests.swift`. |
| `Apps/SoftDeck-macOS/Services` | New `LocalAgentActions.swift` and `LocalAudioActions.swift`. |
| macOS composition and presentation | Updated `AgentAppDelegate.swift`, `AgentStatusModel.swift`, `AgentServiceViews.swift`, `AgentMenu.swift`, `AgentCapabilities.swift`, `project.pbxproj` and `Localizable.xcstrings`. |
| Tests | Updated `AgentStatusModelTests.swift`, `AgentMenuTests.swift`, and `ControlTests.swift`. |
| Documentation | `Documentation/Actions/`, three security and permission guides, this report and the roadmap/index links. |

No new package, entitlements, drivers, helpers or signing settings were introduced.

## Verification

| Check | Result |
| --- | --- |
| Shared packages | Eight manifests validated and resolved. All packages built. 78 tests passed, including five new dispatcher/authorization tests and the Phase 06/07 TLS fixtures. The routing tests confirm that unimplemented action endpoints stay closed. Additional tests cover typed audio validation, default denial, replay, throttling, and WSS request correlation. |
| Configurations | Both applications built in Debug, Staging and Release with local signing settings. No Swift concurrency diagnostics were reported. |
| iPhone Simulator | Nine unit tests and seven UI tests passed, including existing Deck and pairing regressions. |
| macOS | Nine standard unit tests and three UI tests passed. The opt-in native test run passed ten tests. The Calculator launch adapter returned successfully and the system reported the application running. |
| Hardware coverage | Calculator was exercised on the host Mac. Audio write behavior across built-in, HDMI, USB and Bluetooth devices and application quit/activation edge cases remain unverified. Xcode reported simulators only, so no physical iPhone/iPad action run was possible. |
| Local verification | SwiftLint and SwiftFormat passed on 164 Swift files. Input refusal, authorization recheck, cancellation, timeout, admission limits, duplicate requests and emergency stop were covered. |
| Security and distribution | No secrets, entitlements or new remote routes were added. Signed Keychain, native sandbox behavior, LAN action requests, per-device grants and remote revocation are outstanding. |
| Performance | The opt-in Calculator test completed in 0.125 seconds. This is test duration and does not represent a throughput or latency benchmark. |

[macOS Applications screenshot](Actions/Screenshots/macos-local-execution.png) shows the local controls exercised by UI automation.

## Setup, release gates and Phase 09

Open the Agent Dashboard → Applications. Expand an installed app for application actions or expand Output audio for the current default device. The UI asks to resume local execution following an Agent stop or restart. App or hardware refusals are surfaced as unavailable or a failed request. Current local actions need no additional privacy setup. Permissions for pending features are documented separately. [macOS permissions](Security/MACOS_PERMISSIONS.md)

Before enabling any remote execution, verify signed Keychain access, TLS identity rotation, live session revocation and physical LAN operation. Complete per-device and per-resource grants, cancellation and session-bound confirmation, then add the typed catalog and execution API and test revocation and emergency stop during queued and active requests. Complete hardware and distribution testing before expanding the native inventory.
