# Desktop Agent pairing service

Before enabling pairing, provision one per-Mac TLS server identity in the login Keychain with certificate label **SoftDeck Pairing TLS**. The identity must include its private key and support TLS 1.3 signing. Use your organization's certificate provisioning or create the local SSL Server certificate on the Mac in Keychain Access with Certificate Assistant. Keep the key on the Mac and grant key access only to the intended signed Agent. A missing identity leaves the listener closed. The app never imports an unidentified certificate bundle or changes global certificate trust. [Apple local TLS identity provisioning](https://developer.apple.com/documentation/network/creating-an-identity-for-local-network-tls)

Open the Agent Dashboard → Devices and Enable Pairing. The readiness indicator, QR, expiry and dynamic port appear after Bonjour registration. Reveal invitation text only when transferring it to your phone. For a manual endpoint, use the Mac's local hostname from Sharing settings or its local IP and the displayed port. Compare both codes and explicitly approve the request. Stop Agent, Restart Agent, Quit and Close Pairing Window close the listener and cancel pending tasks.

Test a properly signed build on macOS 14 and newer, with particular attention to local-network privacy and Keychain access on macOS 15 and newer. The Agent starts all unrelated services without pairing enabled. Pairing is intentionally separate from the future WebSocket listener.

## Provisioned development build

Set `SOFTDECK_MACOS_DEVELOPMENT_TEAM` to your Xcode development Team ID and run `Scripts/build.sh macos Debug`. The signed path embeds a development provisioning profile and gives the Agent access to its own data protection Keychain group. The TLS server identity still belongs to the login Keychain. The build opens the dashboard directly when the operator launches the app with `open -a "/path/to/SoftDeck Agent.app" --args --show-dashboard`.

When testing on an iPhone, join the same LAN, allow the app’s Local Network access, and scan the Agent’s private QR. Confirm the matching code on both devices. After pairing, start Control Service and select Connect for the trusted Mac on the iPhone.
