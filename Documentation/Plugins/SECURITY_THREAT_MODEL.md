# Security threat model

The host rejects namespace collisions, malformed and noncanonical envelopes, invalid signatures, unsigned capabilities, unapproved or revoked keys, namespace takeover after uninstall and incompatible dependency changes. No package paths are materialized. Action invocation checks revision and identity before dispatch. A plugin cannot directly access credentials, execute source code, select an arbitrary endpoint or change Agent trust. Local publisher choices, offline revocation and an already dispatched remote effect remain operational trust boundaries.
