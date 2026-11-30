# Execution runtime

A compiler checks the definition graph, disabled dependencies, action allowlist, and parallel restrictions. A plan captures the root and each reachable dependency revision. Swift TaskGroups enforce the monotonic run and action deadlines. An actor owns the shared step budget and activity counters. Per-scope variables never enter the monitor or the wire.
