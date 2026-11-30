# Request and response

`ControlRequests` assigns a fresh UUID to each request. It accepts a response only for its session and an outstanding matching UUID. Late, unmatched, and duplicate responses are dropped. Each request completes once. Timeouts, cancellation and session shutdown release pending slots. No request is automatically replayed across reconnect. The default reply deadline is 8 seconds, and writes have a separate 5-second bound.

The synchronized client uses the same correlation path for its health and snapshot reads. Disconnect uses a shorter deadline and cancels the socket when the deadline expires.
