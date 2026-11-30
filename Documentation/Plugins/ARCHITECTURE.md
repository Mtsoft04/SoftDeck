# Plugin architecture

The Phase 12 audit found a session-bound desk control registry, a typed iOS Macro runtime, a separate request review surface for HTTP and AI, and a versioned SwiftData library. Plugins can call the existing host adapters through a limited declarative operation model. A plugin package must have no ability to access URLSession, Keychain, executable loading or the Mac protocol directly.

The iOS host owns installed packages and user grants. Mac audio continues through the existing authenticated session and its own per-session grant. Remote plugin execution and capability negotiation require a separate protocol extension. Production distribution requires reviewing the package policy with App Review.

```mermaid
flowchart LR
    Package[Local plugin package] --> Verification[Manifest and signature checks]
    Verification --> Approval[Publisher approval and install review]
    Approval --> Store[SwiftData installations and grants]
    UI[Deck or Macro Action] --> Authorization[Check invocation and revision]
    Store --> Authorization
    Authorization --> Allowlist[Compiled host operations]
    Allowlist --> Local[Message or scoped counter]
    Allowlist --> Review[Existing HTTP and AI review]
    Allowlist --> Audio[Existing authenticated Mac audio]
```
