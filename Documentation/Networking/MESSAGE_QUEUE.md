# Queues and limits

| Resource | Limit |
| --- | ---: |
| Frame | 65,536 bytes |
| Concurrent pending requests per client | 16 |
| Concurrent outbound application writes | 8 |
| Pending invocations per caller | One response per correlation |
| Started or opening server connections | 8 |
| Pending listener events | 8 |
| Authenticated clients | 1–5, one per device |
| Admissions | 24 per 10 seconds |
| Authenticated server requests | 20 per second per session |
| Replay window | 128 most recent request IDs |
| Server event subscriptions | One per session |
| Inventory | 256 entries, at most 32 per page |

Queue saturation rejects new work rather than retaining an unbounded backlog. The operation deadlines bound retention. The receiver consumes one WebSocket message at a time.
