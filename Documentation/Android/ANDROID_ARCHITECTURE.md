# Android architecture

```mermaid
flowchart TD
    UI[Material 3 Compose and typed routes] --> VM[Workspace ViewModel and StateFlow]
    VM --> Store[Room workspace store]
    VM --> Desktop[Desktop connections]
    Desktop --> Discovery[Android NSD and manual address]
    Desktop --> Identity[Android Keystore and encrypted trust]
    Desktop --> Control[TLS 1.3 pairing and WSS]
    VM --> Core[Portable Kotlin workspace and backup]
    Store --> Core
    Core --> Protocol[Control v1 fixtures]
```

The Activity wires the ViewModel with Android adapters. The UI observes a lifecycle-aware StateFlow. The portable workspace, backup and proof helpers compile in the JVM core. The Android app module binds NSD, the Keystore, QR scanning and authenticated Control v1 sessions to the UI.
