# Execution state machine

A persisted admission starts queued, followed by running and waiting activity. Cancelling marks escrowed work until its runtime task settles. Terminal results distinguish succeeded, failed, partial, cancelled, timed out, interrupted, and unknown remote outcome. SwiftData rejects duplicate terminal updates. An unknown outcome takes precedence over local cancellation when a dispatched remote step may have changed the Mac.
