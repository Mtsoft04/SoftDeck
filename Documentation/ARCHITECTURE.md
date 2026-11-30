# Architecture

The iOS app owns its dashboard, typed navigation and window state. The macOS Agent owns its menu bar and local process lifecycle. Both apps compose the same Swift application contracts with local infrastructure. The evaluation Windows Agent and Android build use separate native implementations.

```mermaid
flowchart TD
  iOS[iOS dashboard and navigation] --> App[Application use cases and coordinators]
  Mac[macOS menu bar and Settings] --> App
  Root[App composition roots] --> iOS
  Root --> Mac
  Root --> Infra[In-memory storage, offline transport and security adapters]
  App --> Domain[Domain entities, policies, ports and events]
  Infra --> Domain
  Infra --> Platform[OSLog and AppKit lifecycle integration]
```

| Layer | Responsibilities |
| --- | --- |
| Domain | `SoftDeckModels` owns typed IDs, validated entities and values, ownership and repository contracts, connection outcomes and event values. It uses only Swift and portable Foundation types. |
| Application | `SoftDeckCore` owns use cases, event delivery, connection and local Agent coordination, clock and identity inputs, and presentation-safe failures. `SoftDeckActions` owns action dispatch through injected security ports. |
| Infrastructure | `SoftDeckStorage` implements memory repositories. `SoftDeckNetworking` owns the JSON representation and memory transport. `SoftDeckSecurity` provides security contracts and safe defaults. The existing OSLog adapter and app-specific AppKit glue wrap native platform services. |
| Presentation | Both apps use small MainActor-isolated Observation models. iOS uses typed routes and a scene-owned stack. macOS uses native menu bar and Settings scenes. Shared SwiftUI spacing comes from `SoftDeckDesignSystem`. |

Use cases receive repository contracts and publish only after a mutation succeeds. Interfaces with external side effects have injected implementations. The running apps use an offline connector, an empty action registry with deny-by-default policies and a temporary in-memory store. iOS remains disconnected and the Agent reports zero connected devices.

## Architecture references

- [Package graph](Architecture/PACKAGE_DEPENDENCIES.md)
- [Domain model and ownership](Architecture/DOMAIN_MODEL.md)
- [Dependency injection](Architecture/DEPENDENCY_INJECTION.md)
- [Presentation and application state](Architecture/STATE_MANAGEMENT.md)
- [Typed event delivery](Architecture/EVENT_SYSTEM.md)
- [Communication, transport and connection state](Architecture/COMMUNICATION_PROTOCOL.md)
- [Action and macro architecture](Architecture/ACTION_ARCHITECTURE.md)
- [Security and trust](Architecture/SECURITY_ARCHITECTURE.md)
- [Architecture decision records](Architecture/ADR/)
- [Phase 02 verification](PHASE_02_REPORT.md)

## Workspace navigation

The iOS library owns Profile, Deck, Folder and switching settings. The existing Deck Editor edits the associated Deck. The macOS Agent can share a selected session’s current application bundle ID through the authenticated revision channel. [Workspace architecture](Profiles/PROFILE_ARCHITECTURE.md)

## Macro execution

The iOS foreground coordinator admits typed Macro plans. SoftDeckCore enforces the shared deadline and budget. The existing authenticated Agent remains the permission boundary for Mac audio. [Macro architecture](Macros/MACRO_ARCHITECTURE.md)

## Phase 12 integrations

User-approved HTTP and AI requests execute on iOS through the origin-bound Keychain and HTTPS client. The Mac Agent retains its existing authorization boundary. [Integration architecture](Integrations/ARCHITECTURE.md)

## Phase 13 declarative plugins

The iOS host authorizes typed package operations from the local plugin registry. HTTP, AI and audio retain their existing review and session authorization paths. [Plugin architecture](Plugins/ARCHITECTURE.md)

## Phase 14 desktop configuration

SoftDeck Studio runs in the Mac Agent. It uses shared Deck editing and stores revisioned documents locally. LAN reads use the existing authenticated channel and a separate publication grant. [Studio architecture](Studio/ARCHITECTURE.md)

## Phase 18 Android

The Android app uses a Compose navigation shell, a Room-backed workspace and Android platform adapters. Its portable Kotlin module owns workspace validation, encrypted backup and Control v1 contract tests. [Android architecture](Android/ANDROID_ARCHITECTURE.md)

## Desktop resources

Studio uses portable Agent and resource IDs in existing Deck bindings. Native locators and approval remain on their owning desktop. The macOS Agent uses the authenticated Control v1 dispatcher for launch requests. The Windows listener implements the same signed TLS control protocol and dispatches to its locally shared Shell registry. iOS holds followed publications and their revision metadata in the existing SwiftData archive transaction. [Resource architecture](Resources/RESOURCE_ARCHITECTURE.md).
