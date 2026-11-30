# Switching rule engine

The deterministic evaluator checks the global automatic switch preference, manual lock and per-Agent setting. It matches exact bundle IDs and enabled targets. A matching Agent-scoped rule wins over a general rule, then higher priority wins. Stable rule UUID order breaks ties. Agent assignment and global fallback apply when no rule matches. The iOS coordinator verifies connection, editor and fullscreen state before activation.

A timed override and rule-conflict warnings are open.
