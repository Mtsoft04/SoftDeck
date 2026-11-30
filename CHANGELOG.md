# Changelog

## Unreleased

- Added macOS Studio resources and per-Agent mobile bindings, plus a Windows local Resource Library.

- Added the 0.18.0 Android development build with a native offline workspace, Room persistence, encrypted local workspace backups, LAN service discovery and Gradle packaging.
- Added Android QR pairing and authenticated audio control for the Mac Agent, with a manual LAN address when Bonjour does not resolve.

- Added Security Center views and a preview for sanitized Mac diagnostic reports.
- Hardened persisted trust data and isolated Apple application test preferences from live device configuration.
- Added security checks, release evidence gates, pinned CI actions and a source dependency inventory for 0.17.0.

- Added encrypted offline backups and optional Supabase snapshot synchronization in iOS Settings and macOS Studio.

- Added local Bonjour discovery, QR and manual pinned TLS pairing, and persistent device trust controls.
- Added the macOS Agent Dashboard, local application registry, permission checks, capabilities, settings, login registration and diagnostics.
- Added the offline iOS shell with adaptive navigation, onboarding, persistent profiles and decks, basic tile editing, fullscreen, and English and Vietnamese localization.
- Added the shared SwiftUI Design System, appearance preferences, adaptive deck tiles and a Debug component gallery.

- Added validated domain models, actor-backed temporary repositories and shared application use cases.
- Added typed app navigation, scene state, events, protocol 1.0 JSON and an in-memory transport.
- Added a connection coordinator, action registry, macro validation and default-deny security contracts.

## 1.0.0 local candidate — 2026-11-30

- Centralized version and build number across Android, Apple and Windows.
- Added signed Android Debug and unsigned Release outputs, unsigned iPhone IPA, Simulator package, Universal DMG and PKG, and self-contained Windows publish archives.
- Added Windows Inno Setup definitions and gated CI artifact retrieval. Windows Setup compilation and Apple Release Desktop Control remain open.

## 0.1.0

- Added the native SwiftUI iOS app and macOS menu bar Agent.
- Added eight local Swift packages with typed domain models, platform-independent contracts and Swift Testing coverage.
- Added Debug, Staging and Release configuration, Xcode app tests, GitHub Actions and local verification scripts.
