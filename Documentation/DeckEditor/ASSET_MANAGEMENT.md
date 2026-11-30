# Asset management

The Photos picker transfers a file to a bounded reader. Source images have a 25 MiB byte cap, a 16,000-pixel edge cap and an 80-megapixel area cap. ImageIO applies the source orientation and writes a single JPEG with a longest edge of 512 pixels and a 256 KiB encoded cap. Each draft can reference at most 64 images and 8 MiB of JPEG data.

SwiftData commits image references and bytes with the deck. A commit prunes assets with no references anywhere in the library. Drafts and undo history keep the assets they need until those snapshots are released. Imported JPEGs are decoded, re-encoded and assigned new reference keys before insertion.
