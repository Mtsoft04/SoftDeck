# Testing

```sh
Scripts/packages.sh verify
Scripts/build.sh all
Scripts/test.sh macos
Scripts/test.sh ios
Scripts/lint.sh
Scripts/format.sh --check
```

If the macOS XCTest runner prompts for Documents access, use a real temporary directory such as `/private/tmp/softdeck-macos-tests` for DerivedData. The Phase 05 native suite passed from this location without granting the runner access.

Swift Testing exercises startup ordering and rollback, cancellation, isolated preferences, fixture bundles, running state, permission/login adapters, diagnostics and default-deny execution. XCTest uses Debug-only per-test preference domains. UI tests read permissions and registration status without starting a request or changing login items. See the [Phase 05 report](../PHASE_05_REPORT.md) for outcomes and manual checks.
