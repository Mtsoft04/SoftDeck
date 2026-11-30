# Draft management

Each deck has a local recovery file keyed by its typed identifier. The actor stores the expected saved snapshot alongside the latest draft. On reopen it recovers only a matching base and ownership. Close offers Keep Draft or Discard Changes. A successful save or explicit discard removes the recovery file.

A stale or unreadable draft displays a recovery error while the saved deck remains available. Recovery currently covers applied inspector edits. Unapplied text in a modal is transient.
