# Revocation and forgetting

Revoke Trust writes a local tombstone even when the peer is offline. Forget Locally changes the local record to a distinct forgotten tombstone. Both states block re-pairing with that identity until the user selects Allow New Pairing and confirms the reset. A revoked entry does not become merely forgotten. Registry history keeps limited public metadata for identity conflict detection. No key material is shared between the devices.

The Mac closes pending pairing when a local trust operation begins. The Mobile pairing sheet cancels when dismissed or backgrounded. Local changes leave the peer's trust record unchanged. Future active sessions must recheck revocation and terminate on policy change. Phase 06 has no active application sessions to terminate.
