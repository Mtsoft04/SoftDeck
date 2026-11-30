# Configuration revisions

The repository compares the saved revision sequence and the actual previous Deck before replacing the document. On success it persists both the new Deck and the next sequence in the same transaction. It retains the latest 256 change summaries with timestamps for display. Order comes from per-Deck revision numbers. Summaries contain counts and change flags.
