# Pairing security

User confirmation is gated by valid identity proofs. The Agent consumes the invitation only after validating the phone's proof and opens one serialized approval prompt. Both confirmation messages are signed for distinct roles and bound to the same canonical transcript. No trust record is written until the Agent approves and receives the phone's signed confirmation. The phone writes only after the Agent signs its acknowledgement. The Agent waits for the phone's signed receipt before reporting success.

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Discovering: Optional browse
    Discovering --> Idle: Cancel or selection
    Idle --> Connecting: Valid private invitation
    Connecting --> Verifying: TLS and ALPN
    Verifying --> AwaitingApproval: Valid role-specific proofs
    AwaitingApproval --> PersistingTrust: Both local approvals
    PersistingTrust --> Paired: Verified acknowledgement and receipt
    Connecting --> Failed
    Verifying --> Failed
    AwaitingApproval --> Rejected
    AwaitingApproval --> Expired
    PersistingTrust --> Failed
    Paired --> Revoked: Confirmed local action
```

Each connection checks its next expected message and has a deadline. Cancelling aborts pending reads and user decisions. A commit already made after both confirmations remains valid if acknowledgement is lost. Distributed writes cannot be atomic, so neither peer may interpret stored trust as an active authenticated session. The next pairing needs a fresh invitation and explicit approvals.
