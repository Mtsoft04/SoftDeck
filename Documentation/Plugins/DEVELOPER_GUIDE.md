# Developer guide

Create or validate a package locally with the platform SDK and the SoftDeckSecurity command-line product.

```sh
swift run --package-path Packages/SoftDeckSecurity softdeck-plugin example /tmp/example.softdeckplugin
swift run --package-path Packages/SoftDeckSecurity softdeck-plugin validate /tmp/example.softdeckplugin --allow-unsigned
```

For signed packages, call canonicalManifest and signedMessage, sign these bytes with Ed25519 using your own offline key, then use build with the 32-byte public key and the 64-byte signature. Keep private keys outside packages, source control, log output and the iOS application.
