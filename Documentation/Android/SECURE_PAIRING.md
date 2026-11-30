# Secure pairing

Use the Debug or Staging Mac Agent built with Android support. Start the Agent and choose **Enable Pairing**. The Mac needs its provisioned SoftDeck Pairing TLS identity.

Open **Devices** in SoftDeck Android and choose **Scan pairing QR**. You can also open a saved QR image or paste **Invitation text** from the Agent. Compare the six-digit code and approve on both devices before the invitation expires.

Android uses the existing SoftDeck pairing protocol. It validates the invitation, pins the Mac certificate, uses the TLS 1.3 exporter and verifies P-256 signatures with a fresh nonce. The phone's signing key stays in Android Keystore. Android stores the paired public key and certificate pin in an authenticated encrypted file excluded from backup.

If Bonjour does not return an endpoint, Android asks for the Mac's local IP or `.local` hostname and the pairing port shown by the Agent. You can also paste the invitation and choose **Connect by address** immediately. The address uses the same certificate pin and approval checks.

To revoke access, use the trusted-device list in the Mac Agent. **Forget on this phone** removes only the phone's copy of the paired desktop record.
