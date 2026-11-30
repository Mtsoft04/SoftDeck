# Logging

The Agent uses OSLog with dedicated categories and the shared logging-level semantics. The public message comes from a closed event enum. Caller-supplied paths, IDs, device names, payloads and error descriptions cannot enter the event API. Agent-owned events can also be retained in the in-memory viewer with up to 200 entries. Turning off retention clears the viewer. Display search, severity and category filters apply to the viewer only.

Users can copy a selected entry or clear the application-owned buffer. The viewer never reads or deletes the unified system log. Its buffer is discarded when the process exits. The deployment configuration supplies the initial retention and severity defaults.
