# Action registry

`SoftDeckActions.ActionRegistry` registers typed handlers by stable `ActionTypeID`. Duplicate registrations fail. Lookup returns the domain action definition. The registry validates schema version, platform, capability, OS permission contracts and parameter shape. It rechecks authorization after asynchronous preparation and event publication. Its live Agent composition remains default-deny and has no registered remote native handler. Local Mac commands use typed application and audio enums.
