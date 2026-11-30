# Local persistence

A single versioned JSON value in the Agent UserDefaults suite stores UUID, creation date and validated display settings. The state includes appearance, Dock visibility, log level and diagnostic retention. The Phase 03 theme preference is read when a v1 record is first generated. Save validates the trimmed name and supported logging level before updating state. The preferences API does not provide a separate disk write transaction callback.

A corrupt or newer unsupported value remains intact and bootstrap offers Retry. Introduce an explicit migration branch and fixture test before changing the schema. No credentials are written to preferences. Launch at login is managed by macOS. The temporary device adapter starts empty.
