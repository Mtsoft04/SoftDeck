# Snapshots and patches

Portable files use the existing schema-1 DeckDocument format. A published LAN envelope carries one Deck ID, schema, sequence and sanitized Deck data. Local writes are atomic typed replacements rather than general patches. Studio does not accept remote patches or snapshot writes in this increment.
