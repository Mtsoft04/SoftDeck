# Protocol reference

The envelope and handshake are documented in [Message envelope](MESSAGE_ENVELOPE.md) and [Session authentication](../Security/SESSION_AUTHENTICATION.md).

| Request | Response |
| --- | --- |
| `system.ping`, `session.disconnect` | Success |
| `system.info` | Agent version |
| `agent.status`, `device.info` | Lifecycle or displayed Agent name |
| `session.info` | Current session ID |
| `sync.snapshot` | Full summary with revision |
| `capabilities.list` | Bounded capability metadata |
| `applications.list` | Bounded page and next offset, requires local consent |
| `permissions.list` | Bounded permission statuses, requires local consent |
| `events.subscribe`, `events.unsubscribe` | Subscription UUID or success |
| `action.execute`, `action.cancel`, `action.status` | Method not supported |

The server-emitted event is `sync.updated`. Authorized errors are enumerated in `ControlFailure`. Unknown or malformed pre-authentication input results in closure.
