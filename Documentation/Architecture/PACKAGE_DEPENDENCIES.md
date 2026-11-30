# Package dependencies

```mermaid
flowchart LR
  iOS[SoftDeck iOS] --> Core[SoftDeckCore]
  Mac[SoftDeck macOS Agent] --> Core
  iOS --> Composition[App composition links]
  Mac --> Composition
  Composition --> Storage[SoftDeckStorage]
  Composition --> Networking[SoftDeckNetworking]
  Composition --> Security[SoftDeckSecurity]
  Composition --> Actions[SoftDeckActions]
  Composition --> Design[SoftDeckDesignSystem]
  Composition --> Models[SoftDeckModels]
  Design --> Models
  Core --> Models
  Storage --> Models
  Networking --> Models
  Networking --> Security
  Security --> Models
  Actions --> Models
  Actions --> Core
  Actions --> Security
  Utilities[SoftDeckUtilities]
```

All eight packages use Swift 6. Production target dependency lists enforce the graph. Both Xcode targets link their direct imports using relative local references. SwiftPM resolves the graph before the targets compile. There are no third-party dependencies.

| Module | Public surface |
| --- | --- |
| Models | Typed IDs, validated models, repository and event ports, connection policy, action definitions |
| Core | Use-case groups, injected clock and IDs, event subscription, coordinators, bundle configuration and OSLog facade |
| Storage | Temporary actor-based in-memory implementation and the Phase 01 compatibility contracts |
| Networking | Wire DTOs, codec, transport ports, Bonjour discovery, pinned TLS and pairing orchestration |
| Security | Identity, trust pins, Keychain adapter and authorization contracts with closed defaults |
| Actions | Handler, validation, registry and execution request processing |
| DesignSystem | Semantic SwiftUI tokens, themes, native controls and domain-to-presentation adapters |
| Utilities | Existing portable string utility |

The former Phase 01 `SoftDeckActions.ActionDefinition` remains available as a simple Codable action descriptor. The richer `SoftDeckModels.ActionDefinition` drives the Phase 02 registry. The Phase 01 generic repository and device descriptor contracts remain available. New workflows use the entity-specific contracts from Models. New implementation details default to internal or private visibility.
