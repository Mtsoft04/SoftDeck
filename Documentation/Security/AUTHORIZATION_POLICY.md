# Authorization policy

An authenticated session receives only the read-only methods enumerated by `ControlPolicy`. Trust and application authorization are separate checks. Install inventory and actual permission statuses require an independent Agent preference that defaults off. When enabled, inventory includes only bounded app display names and bundle IDs. Raw paths, process details, account names, private keys, pairing codes, and arbitrary commands are excluded.

No command handler is connected to any WebSocket path. Unknown methods, action methods and unauthorized subscriptions are denied. Device trust changes close matching sessions and every protected request consults the current trust store.
