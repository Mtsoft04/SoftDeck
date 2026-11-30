# Remediation register

| ID | Severity | Finding | Status |
| --- | --- | --- | --- |
| SD17-01 | Medium | Mac Studio UI fixtures could consult an existing daily backup schedule and credentials | Fixed through injected denied credentials and disabled schedule for test mode |
| SD17-02 | Medium | iOS control preferences and pairing name used the default suite during isolated tests | Fixed with a per-test suite |
| SD17-03 | Medium | A corrupt trust archive could contain conflicting peer records | Fixed through structural validation and bounded persistence |
| SD17-04 | Low | Diagnostic check labels were unrestricted strings and copying had no preview | Fixed with typed labels and a preview snapshot |
| SD17-05 | High release gate | DNS preflight and underlying HTTPS connection can resolve separately | Open. Peer-address enforcement and end-to-end verification are required |
| SD17-06 | High release gate | Live authorization, revocation and cross-account cloud checks lack release-version evidence | Open. See [quality gates](../Testing/QUALITY_GATES.md) |
