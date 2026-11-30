# Action protocol reference

The Phase 07 authenticated WSS v1 envelope is unchanged. An `action.execute` request can carry the optional typed `audio` field with exactly one of `volume-up`, `volume-down`, `mute`, or `unmute`. The ordinary response envelope correlates success or an error with the tap. A server without an audio handler returns `methodNotSupported`. A server with the handler requires a local grant for the same authenticated session. Mixed audio and read/subscription fields are invalid.

`action.cancel`, `action.status`, action catalog and action history endpoints remain unavailable. Retry behavior is explicit and the iPhone never resends an action automatically after disconnect or timeout.
