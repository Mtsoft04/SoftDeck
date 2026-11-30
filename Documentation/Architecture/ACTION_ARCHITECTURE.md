# Actions and macros

```mermaid
flowchart TD
  Request[Typed request] --> Auth[Require authenticated session and authorize action ID]
  Auth --> Lookup[Look up registered handler]
  Lookup --> Check[Check platform, schema version, permissions and capabilities]
  Check --> Validate[Validate config schema and handler rules]
  Validate --> Invoke[Invoke handler with cancellation]
  Invoke --> Result[Structured result and completion event]
  Auth --> Denied[Typed denied error]
  Check --> Denied
```

An action type uses a stable lower-case namespace of at least three segments. Each definition declares its category, platform set, capabilities, permissions, version and schema. The registry actor registers one handler per type ID and rejects duplicate registrations and unknown types. The schema validates required fields, unknown fields and mismatched types before a handler runs. The action request has an identity, configuration and schema version. The result carries execution identity, status, timestamps, structured failure and optional typed output.

Execution fails closed before handler invocation. The execution context is constructed by the trusted local application and must never be reconstructed from request claims. The registry consults action authorization and independent capability and permission policies. Errors from a handler become a fixed failure code. Cancellation propagates to the caller and emits a completion event if invocation began. The echo handler is compiled only in the test target. The app roots register no handlers.

Macro steps are an ordered list with action, delay, conditional, repeat, parallel and reference cases. Definitions declare timeout, any retry policy and stop/continue-on-failure behavior. Validation caps nesting and reference depth at 8 and expanded work at 256 steps. Repeats are bounded and recursive references are rejected both directly and across definitions. A future `MacroExecutor` must enforce timeout, honor cancellation and return a structured execution result. No macro engine is wired.
