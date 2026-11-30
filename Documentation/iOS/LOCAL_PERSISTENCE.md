# Local persistence

`SoftDeckStorage.SwiftDataLibrary` is an actor-isolated adapter for the existing profile, deck, button and settings repository contracts. Domain models remain framework-independent. The adapter shares integrity validation with the in-memory implementation.

| Level | Stored information |
| --- | --- |
| SwiftData schema `LibrarySchemaV1` (1.0.0) | A unique `LibraryDocument` with a stable key and encoded archive bytes |
| Archive version 1 | Seed marker, settings, profile DTOs, deck DTOs and button DTOs |
| Button DTO | Stable identity, owner, position, title, tint, icon, enabled state and ordered typed bindings |
| Settings | Onboarding, appearance, selected profile/deck, haptics and deck display preferences |

```mermaid
erDiagram
    PROFILE ||--o{ DECK : owns
    DECK ||--o{ BUTTON : owns
    BUTTON ||--o{ ACTION_BINDING : contains
    LIBRARY_DOCUMENT ||--|| LIBRARY_ARCHIVE : encodes
    LIBRARY_ARCHIVE ||--|| SETTINGS : contains
    LIBRARY_ARCHIVE ||--o{ PROFILE : contains
```

SwiftData loads in structured asynchronous bootstrap. A mutation is validated against a proposed snapshot. The actor replaces cached state only after the context saves. Storage failures roll back the context. CloudKit is disabled. The library lives in the app sandbox. The bundled Developer, Media and Office templates contain disabled action bindings and no command payloads. Seeding records and the seed marker in the same save prevents reseeding an intentionally empty library. Opening an existing unseeded library preserves any records it contains.

Phase 03 kept deck data in memory. Phase 04 imports only the existing local appearance preference on the first successful initialization. Unknown archive versions, malformed data and store-open failures show a recoverable startup screen. Retry uses the same store, which is retained. Future archive changes require a versioned decoder and migration fixtures from v1. Future changes to persisted SwiftData fields require a successor VersionedSchema and tested migration plan. Review the original-store recovery path and disk compatibility before releasing a migration. [Apple SwiftData model actors](https://developer.apple.com/documentation/swiftdata/modelactor)
