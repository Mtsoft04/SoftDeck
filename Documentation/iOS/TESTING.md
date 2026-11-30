# Testing

```sh
Scripts/packages.sh verify
Scripts/build.sh all
Scripts/test.sh ios
Scripts/test.sh macos
Scripts/lint.sh
Scripts/format.sh --check
```

Set `SOFTDECK_IOS_DESTINATION` to an iPhone or iPad destination reported by `xcodebuild -showdestinations` to check each idiom. The iOS XCTest suite covers first launch and relaunch, finish and skip, tab/sidebar navigation, profile switching, offline feedback, profile creation, rename and confirmed deletion, editor save and cancel, fullscreen rotation, Vietnamese appearance and the Debug gallery. Screenshot attachments are exported from the XCTest result bundle.

Unit tests use in-memory storage with deterministic IDs and a fake idle-timer adapter. Storage tests use isolated temporary disk files where testing a reopened or corrupt store requires disk behavior. Each iOS UI test uses a distinct Debug-only UUID store, reused only within a test on relaunch. Test data never replaces the normal application library. The native builds and test results are recorded in the [Phase 04 report](../PHASE_04_REPORT.md).
