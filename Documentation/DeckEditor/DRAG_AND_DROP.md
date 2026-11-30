# Drag and drop

A tile exposes a native SwiftUI drag payload containing an editor-session identifier and a button identifier. A target accepts exactly one matching source from the current draft. Dropping onto an empty cell moves the button. A drop on an occupied cell swaps the two. Both paths share one validation and undo operation. Hover updates the target outline, and cancellation leaves the draft intact.

Move Left, Right, Up and Down are available through each tile’s context menu and accessibility actions.
