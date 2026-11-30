# Dependency injection

`AppDependencies` and `AgentDependencies` are the process composition roots. Each creates one temporary in-memory repository actor and passes its separate ports through `ApplicationRepositories`. `ApplicationServices` constructs feature use cases against those ports. Mutations receive an explicit clock, ID generator and publisher through `MutationContext`.

The roots also own the event bus, OSLog facade, connection coordinator, registry and security ports. They inject an offline connector, a rejecting authenticator and unavailable credential storage. Action authorization, permission and capability checks default to denial, and the registry has no live handlers. Both roots construct time separately from connection deadlines, which use continuous time by default.

Preview roots use the same dependency graph with isolated memory and a fixed wall clock. Unit and package tests construct local fixtures, actor fakes and deterministic clocks or event collectors as needed. The iOS fixture demonstrates injecting UUIDs and time through the app constructor. Registry tests explicitly opt into test authorization and register a harmless echo handler. Feature models receive use cases or coordinators through constructors.

In-memory settings and records expire with the process. Production storage, credential handling and network adapters can be introduced at these roots once their contracts are ready.
