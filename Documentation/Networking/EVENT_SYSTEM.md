# Events

A client may subscribe to `sync.updated` once per authenticated session. The server assigns a subscription UUID and verifies it for unsubscribe. Events include revisioned summary data and the subscription UUID. The client rejects a foreign subscription and ignores duplicate or stale revisions. One early event can be held during snapshot bootstrap. Detected revision gaps trigger a bounded full refresh. Events and pending subscriptions are discarded with their socket.
