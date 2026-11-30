# Resource synchronization

On Mac, publish a saved Studio Deck and grant its download to the current mobile session. Later revisions of the same published Deck replace the publication without dropping its existing session grants.

On iOS, a publication can be imported as an editable copy or followed separately. Followed copies check for newer revisions every 15 seconds while the app is active and connected to the originating Agent. The local Deck and button IDs remain stable. A local edit causes a conflict and stops the replacement, preserving the edited Deck. Stop following from the Studio download screen to keep it as a local Deck. On Android, a download creates a read-only copy in the current profile and checks for newer revisions while the same Mac is connected. Both copies remain available offline.

SoftDeck archives carry the portable Agent and resource IDs without private locators. Apple file imports keep these references disabled until configured from the resource picker. Mac registry entries and session approvals are never part of Cloud synchronization or a SoftDeck backup. Live cross-platform edits and an independent resource-icon endpoint remain pending.
