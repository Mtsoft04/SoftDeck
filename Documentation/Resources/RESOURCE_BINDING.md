# Resource binding

The action type is `softdeck.resource.open`. Its configuration has `schema = 1`, `agentID`, `resourceID` and `mode`. The supported modes are Open, Reveal and Activate, with applicability determined by kind and platform.

A tile can store alternatives for multiple Agent IDs. Mobile selects the matching enabled press binding for its currently selected authenticated Agent. A missing match produces an unavailable state. Relinking the same local UUID preserves the tile and its appearance. macOS Studio users can edit a binding from the tile inspector or drag a resource into a slot.
