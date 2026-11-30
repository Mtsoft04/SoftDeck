# Studio architecture

The existing macOS Agent hosts one Studio window and one local Studio store. SoftDeckStorage supplies the same DeckEditorModel, Drafts, image processing and SwiftData library used on iOS. The view layer only authors configuration. Published decks travel through the existing authenticated WSS service and receive a separate ephemeral read grant.

```mermaid
flowchart LR
    Studio[Studio Editor] --> Commands[Shared Deck commands]
    Commands --> Draft[Local recovery draft]
    Draft --> Store[SwiftData deck revision]
    Store --> Export[Portable Deck file]
    Store --> Publish[Immutable published revision]
    Publish --> Grant[Per-session read grant]
    Grant --> WSS[Authenticated WSS]
    WSS --> Review[iOS import preview]
    Review --> Copy[New Deck in active Profile]
```
