# Endpoint security

Public HTTPS on port 443 is supported. Embedded credentials, literal IP endpoints, known sensitive query names, fragments, and local or special-use resolved addresses are rejected. The transport rejects redirects and retains platform TLS validation. Users approve the effective URL and body before dispatch.

URLSession may perform its own DNS lookup after the preflight or honor device proxy or VPN settings. Preflight limits accidental private destinations but cannot guarantee DNS pinning. The app offers no private-network endpoint mode. A future backend requires verified egress enforcement at the network boundary.
