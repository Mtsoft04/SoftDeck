# Capability registry

The local catalog lists discovery, application management, keyboard and text, media, screen capture, system lock, navigation, macros, HTTP, AI and plugins. Entries use stable identifiers, shared action categories, declared platform and a schema version. The registry maps application discovery to live service health. It reports keyboard, text and screen prerequisites from verified permission status. Those actions remain planned even with trusted OS permission.

```mermaid
flowchart TD
    Category["Capability definition"] --> Kind{"Local discovery?"}
    Kind -->|Yes| Health{"Registry operational?"}
    Health -->|Yes| Available
    Health -->|No| Unavailable
    Kind -->|No| Grant{"Missing a related grant?"}
    Grant -->|Yes| PermissionRequired["Permission required / Planned"]
    Grant -->|No| Planned
```

Only discovery counts as available. The UI filters availability and can list all planned items. Agent-local capability status is separate from both wire advertisement and action authorization.
