# Security tests

Scripts/test-security.sh runs the secret scan and relevant Swift suites. New cases exercise malformed persisted trust records, storage bounds, a revocation race and 256 bounded malformed frames. Tests use synthetic inputs and no third-party endpoint.
