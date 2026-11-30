# Streaming

The iOS client bounds byte consumption and incrementally parses SSE blocks, including fragmented fields. The Assistant and run views show text while a request streams. Cancelling invalidates the ephemeral session. The server may still have accepted the request, so an interrupted run can record an unknown outcome. The client never restarts an incomplete stream automatically.
