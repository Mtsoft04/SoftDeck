# Action definitions

Each action has a slug, display name, operation code and optional plain message. The full type is plugin.<plugin-id>.<action-id>. Deck stores the type in an ActionBinding. The list uses authorized installed actions and preserves a missing binding visibly. Execution rechecks live authorization. Macro actions can capture a string or integer output in a named variable. Remote execution uses the existing session-gated audio action. Sessionless plugins are not registered in the remote Action Registry.
