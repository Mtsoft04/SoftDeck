# Profile data model

The original Profile carries its ID, name, description, icon, order and timestamps. Workspace preferences hold favorite, enabled state, accent, root, default and last Deck. A distinct settings record holds the global fallback, up to ten recent Profiles, mappings and Agent assignments.

Each Deck has one owning Profile. A Folder contributes a distinct Deck of the same Profile. A Deck can belong to at most one Folder. A shortcut references a destination by typed ID and has no ownership relationship.
