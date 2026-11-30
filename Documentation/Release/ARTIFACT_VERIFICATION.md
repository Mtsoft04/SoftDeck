# Artifact verification

Use `Scripts/build-all.sh --verify-only` or `(cd Release/v1.0.0 && shasum -a 256 -c SHA256SUMS.txt)`. The first command also compares the manifest inventory, sizes and digests. Signing and provisioning are recorded separately from byte integrity.

Generation verifies APK metadata and signatures, AAB structure and signing, Apple bundle platform and signing, DMG mount and PKG payload, and Windows publish PE results. Runtime coverage refers to an explicitly tested artifact or fixture.
