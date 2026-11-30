# Editor architecture

The iOS target owns editor presentation and interactions. The shared storage package owns validated snapshots, portable encoding and the SwiftData transaction. Existing domain models remain the source of grid, action binding and appearance constraints.

```mermaid
flowchart LR
    H["Deck and Profile screens"] --> W["Deck editor"]
    W --> M["Observable editor model"]
    M --> D["Validated DeckDocument"]
    W --> R["Draft and file actor"]
    W --> L["LibraryModel"]
    L --> S["SwiftDataLibrary"]
    H --> C["Authorized audio path"]
```

The context menu, drag and the accessibility move actions all call the same model methods. File import has a read-only preview and creates a separate deck after confirmation.
