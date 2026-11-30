# Phase 18.11 — Universal Desktop Resource Launcher

**Implementation is partial.** macOS has a Studio-to-mobile resource path. Windows now implements QR pairing and authenticated resource control. Both physical phone clients passed the Windows protocol test against Windows Core on macOS. Native Windows mobile runtime and automatic discovery remain open.

## Repository audit

The macOS Agent already had an application registry, lifecycle, an action dispatcher, session grants and a Studio Deck publication endpoint. Apple Decks use versioned documents and existing image assets. iOS could import a published Deck and had an existing Macro runtime. Android had signed pairing and Control v1 audio with a local Room workspace. Windows had local audio and portable fixtures, with no authenticated server. Cloud and backup use portable documents. Plugin execution remains independent of resource opening.

## Implemented

| Surface | Implementation |
| --- | --- |
| macOS | Local registry, existing application discovery, file and folder selection, website entry, Finder and library drops, content-hashed tile icons, relink, validation, permissioned Open, Reveal and Activate, Studio resource Macro steps |
| Windows | WPF Deck Editor with local drafts and published revisions, WPF Resource Library, local registry, file/folder selection, Explorer drop, website, filtering, rename, relink, local icons, Shell open and selection in Explorer, executable SHA-256 validation, opt-in QR pairing, DPAPI trust and revocation, authenticated resource sharing |
| iOS | Approved resource picker and search, copy or follow a Studio publication in the foreground, per-Agent bindings, manual IPv4 fallback, correlated execution and resource Macro steps |
| Android | Ordered local resource Macros, approved resource picker, Studio Deck download and foreground revision updates, portable JPEGs, per-Agent bindings, correlated execution and Room persistence |
| Networking | Control v1 request methods `resource.list` and `resource.open` using typed UUIDs and modes, owner checks, independent session grants, request correlation and replay protection |
| Storage | Versioned local registries, DPAPI-protected Windows identity and trusted phones, an additive local Studio follow ledger and additive Android JSON fields. No SwiftData or Room schema migration was needed. Ordinary Apple portable exports retain valid resource references disabled. |

The new shared binding lives in [SoftDeckModels](../Packages/SoftDeckModels/Sources/SoftDeckModels/ResourceBinding.swift). Native resource stores and execution are in [macOS](../Apps/SoftDeck-macOS/Services/DesktopResources.swift) and [Windows](../Apps/SoftDeck-Windows/SoftDeck.Windows.Core/DesktopResources.cs). Studio uses its existing Deck editor and revision store. Android parses existing Studio publications and persists them through its existing workspace repository.

## Verification

- Android on a real ZTE Blade A55, Android 14, passed the isolated macOS LAN test. It decoded a QR image and verified a Studio Deck revision, the approved catalog, a denied unknown ID, a successful registered ID, TLS pin mismatch and revocation. The Swift test server used the production WSS stack with a test action handler.
- All 12 macOS unit tests passed. The opt-in native smoke test opened a generated TXT through the production NSWorkspace adapter after local registration and approval.
- Windows ARM64 Debug cross-build passed PE validation. In Windows 11 ARM64, the transferred archive was checksum-verified. The local library registered a generated TXT, showed its icon and validated it as Available. Notepad displayed its contents. The Windows portable suite passed 12 tests.
- The iOS Simulator and signed iPhone builds passed. On an iPhone 14 Pro Max, all 18 unit tests passed, including LAN pairing and authenticated download of Deck revision 7 and the approved resource catalog. The iPhone applied revisions 7 and 8 with stable local button IDs, then issued the resource command and the macOS test handler confirmed it. The full mobile UI route from Studio to playback, direct camera and Finder drag, and wider resource/mode coverage remain open.
- Follow-up on 30 November 2026. Windows ARM64 and x64 Debug cross-builds passed PE validation. The prior Windows VM smoke test used an earlier local-only binary. The VM resumed with intermittent display/input and the one-shot package transfer did not complete. The new build's native Windows Shell launch from a phone remains unverified.
- ZTE and iPhone both passed the Windows Core TLS 1.3 pairing and authenticated WebSocket resource tests over LAN against a server running on macOS. The ZTE additionally verified comparison codes, incorrect certificate pin rejection, foreign Agent ID, unknown resource ID and revocation. This fixture records authorized actions instead of launching Windows Shell.
- The ZTE timed out during both Bonjour discovery runs. Direct LAN IPv4 then passed QR decoding, matching codes, pinning, Studio publication, resource execution, audio authorization and revocation against the macOS fixture. The Android app installed onto the phone matched the SHA-256 of the new signed Debug APK.
- The final shared Swift networking suite passed 49 tests. Storage passed 41 tests including followed revision persistence, stable IDs, foreign-publisher and stale-version rejection, conflict preservation and stopping a follow. Android lint/core validation and 12 portable Windows tests passed. NuGet reported no known vulnerable direct or transitive Windows packages from its advisory feed.

## Android Macro and Windows Deck Editor follow-up

- Android persists local resource Macros with 2–12 ordered steps for one selected Agent. The normal command dispatcher stops after a failed step, supports stopping unsent steps, applies a 45-second overall deadline and reuses existing authenticated resource requests.
- Windows can create, rename, resize and delete Deck drafts, assign and clear buttons for shared resources, and publish or withdraw a saved revision. Published snapshots use the existing mobile JSON contract and exclude resource locators. Draft saves preserve the last published snapshot.
- Physical ZTE testing verified Windows Deck download, ordered Macro dispatch through the Android controller, stopping, failure handling and device revocation. A physical iPhone decoded the same Windows-generated Deck and dispatched its resource binding. Both used the Windows Core LAN fixture on macOS with mock launches.
- Windows ARM64 and x64 Debug cross-builds passed PE checks and 13 Windows portable tests passed. The Windows VM console remained black and its previous guest address did not respond. Native WPF acceptance and native Shell execution remain unverified.

## Build and source inventory

- iOS and Android were installed and launched on the connected phones. The signed Android Debug APK matched the installed SHA-256. Windows ARM64 Debug was cross-built on the Mac and its ZIP was verified in the VM. No software was published.
- Added the resource binding and summary, macOS local registry and Studio controls, Windows local registry and Resource Library, and Android Studio Deck codec. Updated the shared Control v1 runtime, Deck export, Apple Macro editor and runtime, and both mobile Deck editors.
- Added `AgentTls.cs`, `LanPairing.cs`, `LanControl.cs`, `WindowsLanServer.cs`, `WindowsLanStore.cs` and the WPF Mobile connection view, plus a Windows Core LAN fixture and physical Android test runner. Windows shares only resource summaries. The existing Shell registry and control formats remain the dispatch and wire contracts.
- Extended `StudioRevisions.swift` and its tests, the iOS Studio download and foreground lifecycle, the paired-device address controls, and both mobile pairing clients. Following a Deck uses the existing SwiftData archive transaction. A local edit blocks automatic overwrite and can be kept by stopping the follow.

## Phase 19 handoff

Phase 18.11 remains open. Remaining work includes native Windows end-to-end operation, DNS-SD discovery, cross-platform transfer of complete Macro definitions, advanced Windows editing and resource types, and expanding native runtime coverage. Phase 19 has not started. [Known limitations](Resources/KNOWN_LIMITATIONS.md).
