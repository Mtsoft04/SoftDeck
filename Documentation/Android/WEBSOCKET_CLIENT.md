# WebSocket client

Start **Control Service** in the updated Mac Agent. Open **Devices** on Android and choose **Connect** beside the paired Mac. Where discovery is unavailable, choose **Connect by address** and enter the Mac's local address and the **Control Service** port. The pairing window and the Control Service have separate ports.

Android negotiates `softdeck-control.v1` over WSS and TLS 1.3. It verifies the pinned certificate, the stored Agent public key and three role-bound P-256 proofs using the TLS exporter. It reports the connection after the initial ping and snapshot succeed. Control runs only while the app is in the foreground.

For audio, turn on **Allow audio commands for this session** in the Mac Agent. Add a tile for volume up, volume down, mute or unmute in an Android Deck and tap it outside edit mode. The app displays the correlated outcome, including a denied grant or rate limit. If a connection ends before confirmation, the app reports that the outcome is unknown. The user can connect again from Devices.

Windows control remains pending. The Windows Agent currently has local audio and protocol fixtures, with no authenticated pairing or WSS listener.
