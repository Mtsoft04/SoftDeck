# Navigation actions

The Phase 09 Button Inspector offers typed destinations for Folder, Deck, Profile, Home and Back. The resulting press binding stores a UUID for targeted actions. Runtime navigation checks the current profile, destination and editing state before acting. Local navigation runs on iOS. Mac audio otherwise uses the existing authenticated path.

Profile export carries validated internal navigation targets and remaps them during import. Removing a destination also removes enabled shortcut bindings to it from the library.

Phase 11 uses `softdeck.navigation.home` when constructing Home bindings so the ID conforms to the domain namespace rule. Decoding still recognizes the earlier Home spelling.
