# Windows CI build

Dispatch **SoftDeck Windows build** for an approved committed revision and the matching version input. The Windows runner builds both payload architectures, runs portable tests, validates PE architecture, verifies the pinned Inno Setup compiler's vendor signature and builds artifact-only outputs.

Run `Scripts/fetch-windows-ci.sh OWNER/REPO RUN_ID EXPECTED_COMMIT 1.0.0 NEW_OUTPUT_DIRECTORY`. This verifies the successful workflow identity, source commit, artifact names, architecture labels and uploaded hashes. A local checkout without HEAD or remote cannot produce or retrieve the hosted install outputs.
