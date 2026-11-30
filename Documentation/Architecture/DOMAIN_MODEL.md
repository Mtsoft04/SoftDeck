# Domain model

```mermaid
erDiagram
  PROFILE ||--o{ DECK : owns
  DECK ||--o{ DECK_BUTTON : owns
  DECK_BUTTON ||--o{ ACTION_BINDING : orders
  ACTION_DEFINITION ||--o{ ACTION_BINDING : configures
  MACRO_DEFINITION ||--|{ MACRO_STEP : contains
  MACRO_STEP }o--o| MACRO_DEFINITION : references
  DEVICE ||--o{ SESSION : identifies
  ACTION_EXECUTION_REQUEST ||--o| EXECUTION_RESULT : completes
```

Each identifier tags a UUID at compile time and keeps Phase 01's single-value JSON encoding. Device, Profile, Deck, DeckButton, ActionDefinition, ActionBinding, MacroDefinition and ExecutionResult are domain types. Wire DTOs have their own module and validated conversion boundaries.

- A profile owns its decks, and a deck owns its buttons. Ownership is immutable through updates. Deleting a parent with children fails.
- Grid dimensions are 1–32 on each axis. Positions are zero-based, contained by the owning deck and unique within it. A grid resize fails if it would invalidate an occupied cell.
- Each actor-owned mutation checks state and updates it in one turn. Updates compare the previously read entity and reject stale snapshots. A move changes the latest button and preserves its other fields.
- Identifiers, timestamps and user-visible fields are validated before writes. Button binding IDs and order indexes must be unique. Bindings sort by execution order. Device and settings collections have independent contracts.
- Macros validate explicit nested steps, repeat counts, delay values, reference existence, cycles, bounded expansion and reference depth. In-memory updates validate the full proposed macro graph before publishing it.
- Configuration objects allow up to 32 named scalar fields. Values are Boolean, signed 64-bit integers or bounded UTF-8 strings. Objects, arrays and null have no domain variant.

The six contracts are `ProfileRepository`, `DeckRepository`, `ButtonRepository`, `DeviceRepository`, `SettingsRepository` and `MacroRepository`. The live composition uses temporary per-process memory. A future persistence adapter must provide equivalent atomicity across owned records.
