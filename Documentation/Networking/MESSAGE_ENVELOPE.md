# Message envelope

| Field | Contract |
| --- | --- |
| `version` | Object with integer `major` and `minor` |
| `id` | UUID for this message |
| `correlationID` | Request message UUID on responses |
| `session` | Session UUID on established-session messages and server challenge |
| `timestamp` | Foundation Codable date, numeric seconds from 2001-01-01 UTC |
| `payload` | A Swift Codable tagged union with one discriminator key |

```json
{"version":{"major":1,"minor":0},"id":"03000000-0000-4000-8000-000000000001","session":"03000000-0000-4000-8000-000000000002","timestamp":817344000,"payload":{"request":{"method":"system.ping"}}}
```

A frame is limited to 65,536 bytes. The initial hello has no session or correlation. An authenticated response requires the exact session and correlation identifiers. Unknown envelope variants are invalid. A mismatched major or minor version ends the session. Sender identity comes from the authenticated socket and trust store.
