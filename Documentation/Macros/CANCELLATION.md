# Cancellation

The monitor offers cancellation for active and queued work. Task cancellation propagates through delays, nested Macro calls and pure parallel groups. An already sent remote request can have an unknown outcome. The app never retries such a request or presents it as a confirmed rollback.
