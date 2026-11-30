# Quality gates

Scripts/quality-gate.sh checks secret patterns, SwiftLint and SwiftFormat. The --release mode rejects open entries and closed entries with no evidence reference in [release-blockers.tsv](release-blockers.tsv). If the register passes, the gate runs regression, advisory restore and both Windows publish targets. Hosted CI builds and runs platform suites separately. Update release evidence only when the matching workflow has been verified.
