# Import and export

The extension is `.softdeck` and the declared uniform type is `com.softmanh.softdeck.deck`. A version-1 UTF-8 JSON document has `format`, `deck`, `buttons` and `images` members. Image values are base64 JPEG, keyed by matching icon references. The file cap is 12 MiB. The grid caps button count at 1,024, with distinct cells and identifiers.

Use the editor’s More menu to export the saved deck or the draft via the document exporter. The native importer previews the layout and asset count, and asks before creating a new deck. Insertion regenerates deck, button and binding IDs. Export and import preserve parameterless audio bindings and clear all parameter values. Other bindings are disabled. Pairing state and authorization are outside the document schema.
