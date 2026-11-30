# Agent lifecycle

Validated settings are a bootstrap prerequisite. The optional application registry initializes before its workspace monitor starts. The monitor sees the initial NSWorkspace snapshot and then launch, termination and activation events. Service startup uses an explicit dependency order and stops in reverse order. A failed optional service leaves usable local Agent features in Degraded state. Required service failure rolls back all initialized services.

```mermaid
stateDiagram-v2
    [*] --> Stopped
    Stopped --> Starting
    Failed --> Starting
    Starting --> Running
    Starting --> Degraded
    Starting --> Failed
    Starting --> Stopped: Cancel and clean up
    Running --> Restarting
    Degraded --> Restarting
    Failed --> Restarting
    Restarting --> Running
    Restarting --> Degraded
    Restarting --> Failed
    Restarting --> Stopped: Cancel and clean up
    Running --> Stopping
    Degraded --> Stopping
    Failed --> Stopping
    Stopping --> Stopped
```

Start, Stop and Restart reject overlapping transitions. Termination cancels bootstrap, invalidates pending startup and releases monitor observers. An in-flight scan checks cancellation and cannot publish an obsolete result after Stop. Running describes local services. The connection service reports Unavailable independently.
