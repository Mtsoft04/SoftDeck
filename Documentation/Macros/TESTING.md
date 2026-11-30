# Testing

| Layer | Regression coverage |
| --- | --- |
| SoftDeckCore | Branches, loop indices, isolated parallel variables, rejection of parallel effects, dependency snapshots, recursive graph and expanded-budget rejection, dry-run isolation, deadline, cancellation, safe-read retries and denied dispatch. |
| Portable files | Fresh disabled imports, string and notification redaction, oversized file rejection and action allowlist checks. |
| SoftDeckStorage | Optimistic revisions, reference integrity, Deck binding cleanup, compatibility with the earlier V1 shape, interrupted relaunch records and persisted history. |
| iOS controller | Duplicate-job rejection and cancelling a queued run during an active run. |
| iPhone and iPad simulators | Create a Macro with a Delay, check Dry Run, bind it to a Deck button, tap the button and inspect the live result. |
| Existing transport and Agent | Authenticated TLS loopback, audio requests and permission checks in the existing package suite, plus Agent UI regressions. |

The simulator workflow uses local Delay for the live step. The security and cancellation tests use injected effects and a clock. This makes them independent of a physical device, a wall-clock delay or an external service. See the [Phase 11 report](../PHASE_11_REPORT.md) for build results, evidence and remaining coverage.
