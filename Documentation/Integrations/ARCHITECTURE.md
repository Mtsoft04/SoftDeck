# Integration architecture

iOS composes an IntegrationController with the existing SwiftData library, Keychain service and a URLSession client. SoftDeckModels owns configuration and history. SoftDeckNetworking validates destinations, constructs requests and parses responses. SoftDeckSecurity stores origin-scoped secrets. The Mac Agent and authenticated desktop protocol keep their existing responsibility.

```mermaid
flowchart LR
UI[Settings, Deck or Macro] --> Review[Request review]
Review --> Budget[SwiftData admission]
Review --> HTTP[HTTP client]
HTTP --> Keychain[Origin-scoped Keychain credential]
HTTP --> Provider[HTTPS service]
HTTP --> Result[Typed in-memory result]
Budget --> History[Metadata history]
```
