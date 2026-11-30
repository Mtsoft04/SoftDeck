# Protocol compatibility

Android uses Pairing v1 and Control v1, including Swift JSON date and UUID formats, two TLS exporter labels, and P-256 signature encodings. The shared Apple protocol now accepts authenticated Android phones in the mobile controller role alongside iOS. The desktop peer remains verified as macOS.

The Mac and Android LAN tests exercise the production pairing publisher and control server on real sockets, using a disposable test certificate and isolated trust. The audio handler records a confirmed command without changing the Mac's volume. Android integration with the Windows Agent is pending its authenticated listener.
