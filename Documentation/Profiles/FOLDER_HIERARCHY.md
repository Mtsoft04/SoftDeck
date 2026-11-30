# Folder hierarchy

A Folder stores its owning Profile, parent Folder, Deck, name and stable ID. The library validates every ancestor chain with cycle detection and a maximum of eight levels. It also enforces ownership and the one-Folder-per-Deck relationship.

Profile details offer creation, nested creation, rename, move, duplicate and deletion. Deletion can remove the subtree or promote direct children. The transaction cleans navigation bindings to deleted destinations and updates active and remembered references.
