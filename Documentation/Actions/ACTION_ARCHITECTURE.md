# Action architecture

The Mac Applications screen is the entry point for Phase 08's local execution. It takes a selected catalog entry or a bounded audio setting. `LocalAgentActions` owns current UI state, validates Agent lifecycle, and passes a typed operation to `LocalActionDispatcher`. AppKit and Core Audio run inside the macOS application target. The shared `ActionRegistry` remains the prospective authenticated action boundary and rechecks authorization just before dispatching a handler.

```mermaid
flowchart LR
  UI[Mac Applications] --> State[LocalAgentActions]
  State --> Queue[Actor dispatcher]
  Queue --> Native[AppKit and Core Audio]
  Queue --> History[Sanitized local history]
  WSS[Authenticated Phase 07 WebSocket] --> Policy[Read-only route allowlist]
```
