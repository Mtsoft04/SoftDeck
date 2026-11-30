# Typed events

`DomainEvent` covers profile and deck mutations, button mutations, active selection, device lifecycle, session transitions, execution requests and completions, and settings. Domain events carry IDs or typed safe snapshots. `EventRecord` associates an ID and timestamp injected by the event bus. Phase 02 emits mutation and selection events from their owners, and connection events from the coordinator. Device discovery is a contract for future use.

`EventBus` is an actor. Its subscribers retain an `EventSubscription` while consuming the stream. Explicit cancellation, iterator cancellation and lease release finish or detach the stream. Termination schedules weak, actor-isolated cleanup. A later publish also removes terminated continuations. Each subscriber has a bounded newest-record retention policy with a default capacity of 32. The oldest buffered record drops on overflow.

Delivery is ordered by the actor's processing of publish calls for each subscriber. Concurrent business operations may publish in a different order from repository commits. Each subscriber sees its own queue, with no replay and no durable delivery guarantee. Consumers that depend on current state refresh authoritative data. Correctness rules and repository operations remain explicit dependencies.
