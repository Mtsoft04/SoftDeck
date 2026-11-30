# Windows Deck Editor

Open **Deck Editor** from the Windows Agent dashboard. Create a Deck, set its name and grid size, and select a slot to assign a resource. The editor accepts resources marked **Share with paired phones** in Resource Library. Enter a title or use the resource name, choose **open** or **reveal**, and save the button. Website buttons use **open**. Clear occupied cells before resizing the grid past them.

**Publish to phones** creates a versioned snapshot of the saved Deck. Publishing is explicit, and future draft edits do not replace the snapshot. The Agent serves at most one published Deck at a time. Paired mobile clients fetch it through the existing Studio download flow. A publication becomes unavailable if any referenced resource is unshared. Stop publishing or deleting the published Deck withdraws it.

The snapshot carries stable Agent, resource, Deck and button IDs with a bounded set of native JPEG icons when available. It carries no private resource locators. Deck drafts and publication state use the local versioned Windows store. Native WPF runtime needs a Windows VM acceptance run.
