# Agent architecture

The existing SwiftUI entry point delegates application events to AppKit. `AgentDependencies` is the composition root. It injects the settings store, registry, permission reader, login adapter, device and trust ports, offline execution/connection services and the log. `AgentState` owns UI-facing state on the main actor. `AgentRouter` selects a Dashboard destination. `AgentBootstrapper` validates local settings before any service starts.

```mermaid
flowchart LR
    App["SoftDeckAgentApp / AgentAppDelegate"] --> UI["MenuBarExtra, Dashboard, Settings"]
    App --> Root["AgentDependencies"]
    UI --> State["AgentState / Router"]
    Root --> State
    State --> Boot["Bootstrap + Preferences"]
    State --> Lifecycle["AgentLifecycle"]
    State --> Diagnostics["AgentDiagnosticsService + AgentLog"]
    State --> Ports["Permission, login, device, connection, action ports"]
    Lifecycle --> Registry["ApplicationRegistryService"]
    Registry --> Scan["ApplicationScanner actor / Bundle"]
    Registry --> Workspace["NSWorkspace monitor"]
    Ports --> Shared["SoftDeckModels, SoftDeckActions, SoftDeckSecurity, SoftDeckNetworking"]
```

SwiftData is used by the iOS library. Agent settings and identity metadata are a small single UserDefaults record. Device metadata uses the existing repository interface with an empty local adapter. The action service uses the shared request, context, result, validation and registry contracts. No package or manifest was added.
