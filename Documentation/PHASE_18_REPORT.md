# Phase 18 — Android Application Development

**SoftDeck Android 0.18.0. Acceptance is incomplete.** The native build has an offline workspace, encrypted local archives and authenticated audio control for an updated Mac Agent. An isolated macOS service passed the real-device test over a manually entered LAN address. Bonjour reception on the tested Wi-Fi and Windows control remain open.

## Repository audit and environment

- The starting workspace contained Swift packages, iOS and macOS apps, portable .NET 10 tests and a Windows evaluation agent. Android sources and Android build artifacts were absent. The local Git repository has no initial commit, so the baseline and work were inspected directly in the filesystem.
- The Phase 17 report and existing wire fixtures informed the Android scope. The follow-up added the Android mobile role to the shared Swift protocol and updated the pairing instructions in the Mac Agent. Shared Swift tests passed 155 cases. The Windows portable test harness passed 10 cases on macOS. These runs did not exercise the physical iPhone, Mac Agent UI or Windows Agent UI.
- Build host was macOS on Apple Silicon. The validated toolchain was JDK 25.0.4.1, Gradle 9.2.0, AGP 9.0.1, Kotlin 2.2.10, KSP 2.3.10, Compose BOM 2025.10.01, Room 2.8.3 and Navigation 2.9.5. Android SDK and target are 36, minimum API is 26, and Build Tools are 36.0.0. Direct versions are in the [Gradle catalog](../Apps/SoftDeck-Android/gradle/libs.versions.toml).
- The two modules are `app` for Android adapters and UI and `core` for portable Kotlin contracts and validation. Dependencies flow from `app` to `core`. The [architecture and module diagram](Android/ANDROID_ARCHITECTURE.md) detail construction and ownership.

## Product coverage

| Capability | Implemented and verified scope | Outstanding acceptance |
| --- | --- | --- |
| Design system and shell | Material 3, shared launcher mark, English and Vietnamese resources, typed Library, Devices and Settings navigation | Full token and component parity, onboarding, adaptive tablet review and accessibility review |
| Local database | Room schema 1 and atomic validated mutations. Instrumentation checks concurrent writes and rollback after an invalid mutation. | Future migration path and upgrade data retention across version codes |
| Security and permissions | Android Keystore P-256 signing identity and AES-GCM protected peer trust. Cleartext and automatic backup disabled. INTERNET and on-demand camera access with scoped document-picker grants. | Hardware-backed key availability and credential storage for other integrations |
| Discovery and device management | Opt-in NSD, QR camera and image reader, manual LAN address, trusted Mac list and local removal. The Mac published both services, and the phone sent NSD queries. | The phone received no services on the tested Wi-Fi. Windows discovery and camera capture acceptance are pending. |
| Pairing and WebSocket | Swift-compatible v1 pairing and WSS on a physical Android phone with a Mac test listener. TLS pinning, exporter, signed proofs, trust persistence, ping and initial snapshot exercised. | Manual approval in both app UIs, automatic reconnect, and Windows interoperability |
| macOS Agent | Mac Agent Debug build passed. The LAN test ran the production Swift publisher and control server using a temporary identity. Signed Android pairing and an audio result passed. | Drive the installed Mac Agent UI, its normal Keychain-provisioned certificate and physical system audio end to end |
| Windows Agent | Portable baseline passed | The Windows Agent has no pairing or WSS listener. No Windows VM was running for this follow-up. |
| Deck and editor | 15 slots, title and binding edits, tile removal, local labels, and correlated remote results for Mac audio bindings | Advanced editing, drag and drop, assets, action library and fullscreen |
| Profiles and folders | Local creation, rename and safe deletion, nested folders and checked ownership | Reorder, context switching and full workflow parity |
| Macro engine | Existing Apple architecture referenced | Android macro editor and runtime |
| HTTP and AI | No runtime providers in the Android app | Destination and secret policy, execution and provider compatibility |
| Plugins | Existing declarative boundary reviewed | Android install, verification, host operation policy and execution |
| Config sync and Cloud | Workspace remains local | Revision sync, conflict resolution, assets, sign-in, backend and cross-platform compatibility |
| Backup and restore | Encrypted export, restore preview and import as copies. Core tests open a Swift envelope fixture and verify Android round trips and tamper rejection. | User acceptance through real document providers, backup listing and mapping existing Apple and Windows workspace archives |
| Diagnostics and performance | App error notices and UI and database instrumentation | Formal cold-start, memory, scrolling, accessibility, tablet and field-diagnostics measurements |

## Security findings

The Android client verifies the Agent certificate pin, the TLS exporter and the Agent's stored P-256 key before enabling control. In the real-device test the client rejected a wrong pin before approval, and the server rejected an action without a grant and a new connection after revocation. Android accepts only the macOS desktop role, and Windows server trust integration is pending.

Local configuration resides in the Android app sandbox. Recovery codes are generated as random 32-byte values and never persisted by SoftDeck. Backup uses platform AES-GCM and HKDF-SHA256. The manifest exports the launcher Activity and specifies no custom intent filters. The security review does not certify the app for distribution.

See [Android security](Android/SECURITY.md), [pairing](Android/SECURE_PAIRING.md) and [protocol compatibility](Android/PROTOCOL_COMPATIBILITY.md).

## Verification and build artifacts

Verification results are completed below with build output and device evidence.

| Output | Signing and intended use |
| --- | --- |
| `Release/Android/SoftDeck-Android-v0.18.0-debug.apk` | Development-signed, installable |
| `Release/Android/SoftDeck-Android-v0.18.0-staging.apk` | Development-signed, separate package ID |
| `Release/Android/SoftDeck-Android-v0.18.0-unsigned.apk` | Unsigned Release APK |
| `Release/Android/SoftDeck-Android-v0.18.0.aab` | Unsigned Release bundle |
| `Release/Android/SHA256SUMS.txt` | SHA-256 of locally packaged files |
| `Release/Android/ANDROID_BUILD_REPORT.md` | Local verification and installation record |

```sh
Scripts/validate-android-environment.sh
Scripts/test-android.sh
Scripts/build-android.sh all
Scripts/package-apk.sh debug
Scripts/package-apk.sh staging
Scripts/package-apk.sh release
Scripts/package-aab.sh
(cd Release/Android && shasum -a 256 -c SHA256SUMS.txt)
```

CI is declared in [the Android workflow](../.github/workflows/android.yml) and has no publishing step. A hosted workflow run remains pending. The [installation guide](Android/INSTALLATION_GUIDE.md) covers Debug installation. Release builds require a separately provisioned signing identity.

### Physical Android verification on 30 November 2026

- Built Debug on macOS and verified the development APK's v2 signature. ADB installed the APK over USB and launched `MainActivity` on a ZTE Blade A55 (Z2450), Android 14 (API 34), `arm64-v8a`.
- `Scripts/test-android.sh --device` passed all three instrumentation tests on the phone. They covered Compose navigation and profile creation, profile persistence across activity launches, the discovery start/stop controls, the local Keystore fingerprint, and Room transaction integrity.
- ADB measured 4,939 ms for the initial cold activity launch and 4,215 ms after reinstalling the APK following Gradle test cleanup. The second launch left SoftDeck installed and in the foreground. No formal startup benchmark, memory or battery measurements were performed.
- The follow-up installed the updated Debug APK on the same ZTE. The Android test read a real generated QR image with the bundled ML Kit model, exercised the app's address fallback after Bonjour timed out, and connected over the Mac's Wi-Fi address. Both peers produced the same comparison code. The server test used the same PairingPublisher and ControlServer as the Mac Agent with an isolated trust store. The installed APK and packaged Debug APK had the same SHA-256.
- The phone rejected a wrong TLS certificate pin. An audio action without a grant was refused, a subsequent authorized mute command returned success, and the revoked identity could no longer authenticate. The test recorded the action in its handler without changing the Mac's system volume.
- Mac Bonjour showed the pairing advertisement on Wi-Fi. In the foreground, Android NSD sent both queries and returned zero services on the network tested. Manual IP and port were exercised over Wi-Fi. The camera path, live Mac Agent UI approvals, Windows Agent control, upgrade data retention and automatic Wi-Fi reconnection remain unverified.
- The final Android Gradle builds, core tests and lint passed. The macOS Debug and iOS Simulator builds passed. The Swift networking suite completed 46 tests with a disposable TLS identity and skipped the separate opt-in LAN test, which passed on its dedicated run. The Release runtime audit queried 153 Maven coordinates and returned zero OSV matches.

## Created and modified paths

- Added the Android project, Gradle Wrapper, catalog, dependency verification metadata, application, Room schema, and core and instrumentation tests under `Apps/SoftDeck-Android/`.
- Added Android validation, build, test, packaging, artifact verification and dependency checks under `Scripts/`.
- Added `.github/workflows/android.yml`, `Documentation/Android/`, this phase report and ignored build outputs under `Release/Android/`.
- Updated `.gitignore`, `README.md`, `CHANGELOG.md`, `Documentation/ARCHITECTURE.md` and `Documentation/ROADMAP.md`.

## Remaining acceptance and Phase 19

Verify Android Bonjour on another LAN and run camera capture and Mac Agent UI acceptance. Windows still needs a pairing publisher, certificate identity, TLS exporter-backed WSS server and per-session grants before Android can control it. Run upgrade and backup recovery on supported Android versions and provision a release key separately. Complete the editing and integration work listed above before closing Phase 18.

Phase 19 is documented in the [roadmap](ROADMAP.md). Cross-platform packaging and installation work were not started.
