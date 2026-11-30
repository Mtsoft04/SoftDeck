# Communication security

Production remains closed while Phase 06 signed distribution and physical device network verification are pending. Development and Staging require an installed certificate and explicit operator activation. Traffic traverses TLS and an application session proof bound to that transport. There is no plaintext transport mode, remote listener configuration, port forwarding, or action dispatch.

Bonjour advertises a routing hint. Nearby hosts can observe its presence or spoof discovery, which may deny service. Certificate pinning and peer signatures prevent a discovery record from granting authority. Enrollment, identity reset, and certificate change remain Phase 06 operator tasks.
