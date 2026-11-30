# Undo and redo

The model tracks up to 20 prior validated snapshots. A new mutation clears redo. Apply in the inspector, swap, resize and bulk operations each create one entry. Hovering and typing in a pending inspector make no history entries. Command-Z and Shift-Command-Z invoke undo and redo with an external keyboard. History ends when the editor closes.
