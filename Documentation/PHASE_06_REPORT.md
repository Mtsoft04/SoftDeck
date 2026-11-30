# Phase 06 — Device Discovery and Pairing

## Audit and compatibility

The audit inventoried 268 project files, reviewed Phase 01–05 reports, the workspace and both targets, all eight packages, the device and trust contracts, app composition roots, Agent lifecycle, native settings, signing and entitlements. Both baseline targets built and all 51 baseline package tests passed. Git was on an unborn main branch with project files untracked. Phase 06 uses the existing iOS library presentation, Agent Devices page, lifecycle and shared device identifiers. The Agent retains offline action authorization and the iOS deck still reports disconnected when no authenticated session is open.

## Implementation and security

| Boundary | Implemented control |
| --- | --- |
| Discovery | Explicit foreground NWBrowser, native DNS-SD endpoint, 32-name presentation bound, optional local host/port entry and Local Network status |
| Agent publisher | Dynamic port, explicit 60/120/180-second window, registration before revealing an invitation, stop on Agent shutdown |
| TLS | Exact certificate digest through a private invitation, TLS 1.3, private ALPN, no resumption or plaintext fallback |
| Wire protocol | Typed length-prefixed frames, 4 KiB payload bound, verified role-specific signatures and channel exporter |
| Identity | Separate persistent P-256 signing keys, stable DeviceID, SHA-256 fingerprint and strict proof verification |
| Authorization | 256-bit one-time invitation, both local confirmations, authenticated acknowledgement and receipt |
| Resource limits | 3 active application connections, 12 attempts per window, 4 per observed host and 90-second connection deadline |
| Trust | Keychain-pinned records, bounded registry, changed-identity rejection, rename, forget, revoke and explicit re-pair |
| UX and privacy | Native Camera scanner on supported iOS hardware, private QR and text on Mac, English and Vietnamese, sanitized diagnostics and OSLog |

Pairing attempt limits are fixed security bounds. The window duration is user-configurable. The six-digit code is used as a channel comparison after exact out-of-band TLS pinning. No code-only mode is available. This is distinct from a formally reviewed short authentication string or PAKE. The listener requires a per-Mac provisioned SecIdentity and fails closed if Keychain cannot supply it. No certificate or signing material is bundled.

[Architecture and discovery flow](Networking/README.md) · [TLS transport](Networking/PAIRING_TRANSPORT.md) · [Wire specification](Networking/PAIRING_PROTOCOL.md) · [Threat model](Security/THREAT_MODEL.md) · [Trust lifecycle](Security/TRUST_MANAGEMENT.md)

## Directory and change inventory

```text
Packages/SoftDeckSecurity/Sources/SoftDeckSecurity/
  KeychainSecureStorage.swift
  PairingIdentity.swift
  PairingTrustStore.swift
Packages/SoftDeckNetworking/Sources/SoftDeckNetworking/
  PairingDiscovery.swift
  PairingPublisher.swift
  PairingTLS.swift
  PairingMessages.swift
  PairingHandshake.swift
Packages/SoftDeckNetworking/Tests/SoftDeckNetworkingTests/
  PairingTests.swift
Apps/SoftDeck-iOS/Features/Devices/
  DevicesView.swift
  MobilePairingView.swift
Apps/SoftDeck-macOS/Features/Dashboard/
  AgentDashboard.swift
  AgentPairingView.swift
Documentation/
  Networking/ Security/ iOS/DEVICE_DISCOVERY.md macOS/PAIRING_SERVICE.md
```

Networking now depends on the existing Security package. iOS composition, routing, Devices and UI tests were updated. The Agent integrates the new view with Dashboard, menu, state, delegate and UI tests. Both projects reference the added sources, Info.plist Local Network configuration and native permission String Catalogs. iOS also declares the Camera purpose. No additional entitlement or third-party dependency was added.

## Verification

Verification uses Xcode 27.1, Swift 6.4 and macOS 27.0.1. The simulator runtime is iOS 27.0. The deployment floors remain iOS 17 and macOS 14.

| Check | Result |
| --- | --- |
| Baseline | Both apps built and 51 package tests passed |
| Package manifest validation, resolution and build | All eight packages passed |
| Package tests | 60 passed, including nine Phase 06 tests |
| New Phase 06 automated checks | Six unit/security cases, two in-memory workflow integration cases, one actual loopback TLS integration case |
| Positive and negative TLS | Credential and exporter agreement completed mutual pairing. An unknown certificate was rejected before application data. |
| Application builds | iOS simulator and macOS Debug passed |
| iOS tests | 9 unit and 7 UI tests passed on iPhone 17. Manual validation passed again on iPhone 17 and iPad Pro after the final presentation and resource fix. |
| macOS tests | 8 unit/integration and 3 UI tests passed |
| Code quality | SwiftLint and SwiftFormat passed for 148 Swift files |
| Bundle configuration | Both targets declare the shared Bonjour type and Local Network reason. Only iOS declares the Camera reason. |
| Real Apple privacy prompts and LAN Bonjour | Unverified on physical hardware |

The loopback TLS fixture was generated outside the repository and imported into memory, without installing trust in the host Keychain. The actual connection used native Network.framework on localhost. An early wrong-pin run was rejected but surfaced as a timeout. The implementation now emits a terminal pin failure from the verification callback, and the loopback negative case passed.

[Simulator screenshots](Networking/Screenshots/README.md) show manual validation on the two devices.

## Manual setup, limitations and security review

Install a stable Apple-signed build, provision the Mac TLS identity and use a phone and Mac on the same non-isolated network. Follow the physical verification procedure for local-network consent, camera, browse, endpoint resolution, both approvals, relaunch, refusal, expiry, offline revocation, re-pairing and stop. Live Bonjour multicast, Mac Keychain ACL behavior, actual device persistence, consent dialogs and QR camera capture still require that run.

Code confirmation is an aid within pinned TLS. The software signing key is protected by Keychain and Secure Enclave backing remains unimplemented. Pairing records are locally atomic and distributed acknowledgements can still fail partially. There is no separate persisted last-seen time before authenticated sessions become available. Xcode exposed simulator devices only. Signed distribution, assistive technology, heavy adversarial network traffic and independent protocol review were also unverified. The automated UI coverage exercises navigation and endpoint validation and leaves the full approval, camera and trust-management UI flows to the manual pass.

[Mac setup](macOS/PAIRING_SERVICE.md) · [iOS procedure](iOS/DEVICE_DISCOVERY.md) · [Security verification](Security/SECURITY_TESTING.md)

## Phase 06 status and Phase 07 handoff

The discovery, pairing and trust code is implemented and verified at the build, isolated workflow and loopback TLS boundaries. Phase 06 still has physical-device and security review gates. Preserve the exact trust pin when designing Phase 07 authenticated WebSockets. Read revocation on every authorization boundary and terminate a future authenticated session when its trust changes. Keep this one-shot pairing listener separate from the future session listener.
