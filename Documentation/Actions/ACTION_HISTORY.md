# Action history

The Agent retains up to 64 terminal records locally in its preferences namespace. Each record contains the request UUID, namespaced action ID, result code and timestamp. It omits identifiers for selected resources, inputs, raw OS errors, transport information and secrets. The Mac operator can clear history after a local confirmation. The read-only WebSocket service cannot query it.
