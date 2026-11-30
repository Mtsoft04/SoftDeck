# Deck dashboard

The dashboard restores the active profile and deck. It shows actual connection state, the profile selector and a deck picker when the selected profile contains multiple decks. The grid adapts its visual columns to width, Dynamic Type and saved preferences. Logical positions and button identifiers stay stable across reflow. Empty slots, missing profiles, missing decks, invalid layouts and offline action attempts have explicit feedback.

`DeckDisplay` builds an `SDDeckBoard` when the active snapshot changes. The tile adapter maps title, icon, tint, position, enabled state and whether bindings are configured to `SDDeckPresentation`. `SDDeckButton` renders interaction states. Normal presses use the offline activation boundary and display the unavailable result. A long press selects an occupied tile. Editing directs both gestures to a draft without using activation.

Basic editing supports a title, a palette tint and a live preview. Save validates the draft and checks the original snapshot before updating. Cancel discards the draft. Editing an empty slot can add a button. The editor preserves existing bindings and icon selection. The full-screen cover reuses the active grid and connection status, with a labelled Exit Fullscreen button and optional screen-awake behavior.
