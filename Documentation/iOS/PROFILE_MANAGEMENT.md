# Profile management

Profiles shows the local name, icon, active flag and counts. A profile detail supports selecting, renaming and deleting that profile. The create sheet saves a new empty profile. Selecting it offers Create Deck on the dashboard.

Names pass through the existing domain validation. The active profile and deck are stored as typed identifiers. When the previous selection disappears, the shell chooses the first remaining profile and its first deck in repository order. It shows an appropriate empty state if neither exists.

Delete presents a destructive confirmation with the number of decks and buttons. Confirming removes the profile, its decks, buttons and embedded bindings in one SwiftData transaction and clears invalid selection. The standard Phase 02 repository delete still rejects profiles with dependent records. The app uses the explicit aggregate-delete method only after confirmation.
