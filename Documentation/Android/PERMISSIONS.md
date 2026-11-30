# Permissions

The app uses `INTERNET` for SoftDeck discovery and encrypted LAN connections. It requests `CAMERA` only when the user opens the pairing scanner. Opening a QR image or entering the invitation uses no camera permission. The QR model runs on-device. File and image selection use the Android picker with scoped access. Future target SDK changes require rechecking Android local network permission rules.
