# Manifest specification

Schema 1 has a reverse-DNS ID, numeric semantic core version, display name, summary, publisher, category, minimum host version, platform list, declarations, explicit dependencies and a bounded list of actions. Slugs are lowercase ASCII. Built-in namespace prefixes are reserved. Permission declarations must equal the set of action requirements. A showMessage action alone can carry bounded plain text. Canonical round trips reject unknown or duplicate fields.

The following example shows the decoded manifest in readable JSON. Use the SDK to encode it before embedding it in a package.

```json
{
  "schema": 1,
  "id": "com.example.softdeck-note",
  "version": "1.0.0",
  "name": "Example Note",
  "summary": "Display a message.",
  "publisher": "Example",
  "category": "productivity",
  "minimumHost": "0.0.0",
  "platforms": ["ios"],
  "permissions": ["display"],
  "dependencies": [],
  "actions": [
    {
      "id": "show",
      "name": "Show note",
      "operation": "showMessage",
      "message": "Hello from SoftDeck."
    }
  ]
}
```
