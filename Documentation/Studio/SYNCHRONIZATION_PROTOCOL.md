# Synchronization protocol

The optional config.deck.get request is carried by the existing authenticated WSS session. A trusted current session requires an explicit Studio grant for the published snapshot. The grant is in memory and publishing a newer revision clears it. The response caps Deck bytes at 40 KiB to fit the existing frame limit. Older peers may report the route unsupported. On iOS the result is previewed and can be imported as a copy. Remote writes, negotiation, incremental patches and automatic sync remain open.
