# Application context protocol

Phase 10 adds optional `activeApplication` to the existing control snapshot and `sync.updated` revision event. The field is a validated bundle ID. Existing clients can decode snapshots without it. Control session authentication, trust checks, subscription identity and revision sequencing apply to the whole message.

The current Agent loop sends changed snapshots on its existing bounded three-second cadence. The app uses NSWorkspace activation notifications to refresh its one current value. It does not persist an application history.
