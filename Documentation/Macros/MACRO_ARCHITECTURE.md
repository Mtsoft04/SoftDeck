# Macro architecture

The repository already has validated Macro definitions, an in-memory repository and a reference graph. The SwiftData library has no Macro records. The iOS app can navigate locally and send four typed audio actions through the authenticated Mac session. The existing remote handler checks an explicit session grant. A local SwiftData record and an iOS orchestrator can reuse those boundaries.

SoftDeckModels owns definitions, scalar variables, expressions and graph validation. SoftDeckCore compiles an immutable plan and executes it with an injected dispatcher and monotonic clock. SoftDeckStorage extends the V1 library archive with optional Macro and history fields. The iOS app coordinates explicit runs and pins the existing authenticated session. The Agent continues authorizing each action request.
