# Asset synchronization

A published Deck can include its referenced JPEG thumbnails if the full sanitized document is under the 40 KiB LAN ceiling. The import path validates dimensions, re-encodes and remaps identifiers. Larger Decks use file export. Separate blob chunks, delta transfer and asset negotiation remain open.
