# Auto-save

A revision change starts a cancellable task with a 650 ms debounce. The draft actor writes atomically and tracks the latest revision to reject late writes. A background transition attempts an immediate flush. Close with Keep Draft awaits its flush. Recovery-file writes leave the saved deck untouched until Save Deck succeeds.
