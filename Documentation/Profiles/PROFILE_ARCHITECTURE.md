# Profile architecture

The iOS shell renders Profiles, Decks and Folders from the same SwiftData library. One actor transaction updates entities, workspace preferences and references. The Phase 09 editor opens the associated Deck by ID.

```mermaid
flowchart LR
    UI["Profile Manager and Deck Dashboard"] --> LM["iOS LibraryModel"]
    EDIT["Visual Deck Editor"] --> LM
    LM --> DB["SwiftData library"]
    MAC["macOS active application observer"] --> WSS["Authenticated control session"]
    WSS --> POLICY["iOS switching policy"]
    POLICY --> LM
```
