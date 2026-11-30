# Roadmap

## Phase 01

Delivered the Swift workspace, offline iOS home screen, local macOS Agent, build configuration and local verification workflow. See [the Phase 01 report](PHASE_01_REPORT.md).

## Phase 02

Implemented the domain, application use cases, in-memory adapters, navigation, events, JSON protocol and connection and action foundations. See [the Phase 02 report](PHASE_02_REPORT.md).

## Phase 03

Delivered the reusable SwiftUI Design System, semantic palettes, adaptive deck layout and Debug gallery. See [the Phase 03 report](PHASE_03_REPORT.md).

## Phase 04

Delivered the offline iPhone and iPad application shell, SwiftData library, onboarding, profile management, deck editing, fullscreen, and settings. See [the Phase 04 report](PHASE_04_REPORT.md).

## Phase 05

Implemented the macOS Agent with native Dashboard, local application discovery, permission checks, lifecycle, persistent settings and diagnostics. See [the Phase 05 report](PHASE_05_REPORT.md).

## Phase 06

Added bounded Bonjour discovery, pinned TLS pairing and explicit per-device trust. Physical verification and review remain release gates. See [the Phase 06 report](PHASE_06_REPORT.md).

## Later phases

Design user-confirmed pairing and review trust, replay and credential boundaries before native transport. Expand deck editing and add authorized actions and synchronization. Evaluate macro execution, AI integrations, plugin isolation and a Windows Agent against the stable protocol.

## Phase 07

Added authenticated read-only WebSocket communication for Development and Staging. Production remains disabled pending release verification. See [the Phase 07 report](PHASE_07_REPORT.md).

## Phase 08

Added the local macOS application and audio action engine. The remote grant and execution pipeline remains gated. See [the Phase 08 report](PHASE_08_REPORT.md).

## Phase 17

Security hardening and verification are in progress. Track release blockers in the [Phase 17 report](PHASE_17_REPORT.md) and [quality gates](Testing/QUALITY_GATES.md).

## Phase 18

The Android development build supports an offline workspace, encrypted backups and LAN discovery. Authenticated macOS connectivity is available in the development build. Windows connectivity and full cross-platform synchronization remain open. See [the Phase 18 report](PHASE_18_REPORT.md).

## Phase 18.11

Studio resource bindings, macOS remote opening and Windows QR pairing, authenticated resource control and Deck publication are in development. Android supports local ordered resource Macros. The [Phase 18.11 report](PHASE_18_11_REPORT.md) tracks runtime evidence and open work.

## Phase 19 local candidate

Cross-platform Build & Packaging covers Android APK and AAB, an unsigned iOS IPA for packaging verification, macOS DMG and PKG, and Windows EXE and MSI. An unsigned IPA requires signing before device installation. Record signing and installation evidence separately per platform.

The local v1.0.0 candidate has verified Android, Apple and portable Windows artifacts. See [Phase 19 status](PHASE_19_REPORT.md) for the Windows Setup, signing and runtime gates.
