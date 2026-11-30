# Application shell

`SoftDeckApp` creates the composition root, a theme manager and a shared idle-timer adapter. `AppBootstrapper` opens the SwiftData library, validates and seeds the starter resource on the first successful initialization, reconciles selection and publishes its result on the main actor. The native launch screen uses the existing named background. The first SwiftUI frame uses the original SoftDeck mark while the library loads.

```mermaid
flowchart TD
    Main["SoftDeckApp"] --> Boot["AppBootstrapper"]
    Boot --> Root["AppRootView"]
    Root --> Onboarding
    Root --> Nav["ApplicationShell / AppNavigation"]
    Nav --> Views["Deck, Profiles, Devices, Settings"]
    Views --> Model["LibraryModel and HomeModel"]
    Model --> Core["SoftDeckCore use cases"]
    Core --> Contracts["SoftDeckModels repository contracts"]
    Store["SwiftDataLibrary actor"] -. implements .-> Contracts
    Boot --> Store
    Store --> DB[("Local SwiftData store")]
    Views --> Design["SoftDeckDesignSystem"]
```

`LibraryModel` exposes a repository-backed snapshot and serializes shell writes while busy. `DeckDisplay` caches the active board positions and button lookup. `HomeModel` observes the Phase 02 connection event infrastructure. `DevicesView` owns its cancellable list load. Onboarding steps, edit drafts and modal state remain transient. The SwiftData actor owns committed data and the theme manager renders persisted appearance.
