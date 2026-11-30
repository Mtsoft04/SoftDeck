# macOS resource execution

The Agent opens approved app bundles, recognized document and media files, folders, HTTP(S) websites, archives and selected project/workspace formats. Open uses NSWorkspace. Reveal selects the item in Finder. Activate addresses a running instance of the exact registered application.

Resource validation checks the kind and recorded file identity and rejects symlinks and unresolved aliases. App records also track their bundle identifier and executable modification date. A missing or changed item must be relinked locally. The development build uses normal macOS access and application association rules. [Apple NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace).
