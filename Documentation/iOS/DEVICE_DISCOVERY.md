# Device discovery and pairing on iOS

Open Devices → Add Device. Choose Find Nearby Agents, Scan QR Code or Manual Connection. Enable pairing on the intended Mac and obtain its private QR or invitation text. An unverified Bonjour selection only locates the same service named in that invitation. Manual IP and port still require the same invitation and TLS pin.

Compare the two codes and confirm on the phone and Mac. After success, the device appears in Devices as paired and disconnected. Only selecting discovery or a local connection can initiate Local Network access. The QR scanner requests Camera access only from its dedicated button. Paste the invitation when the scanner is unsupported or inaccessible. Devices exposes rename, revoke, forget and explicit re-pair controls.

Physical verification requires a developer-signed iPhone or iPad, a Mac with its TLS identity provisioned, and a network allowing peer traffic. Verify browse, manual lookup, QR, both approvals, relaunch, rejection, timeout, revocation and Agent Stop. Simulator runs do not verify permission consent.

## Physical verification procedure

1. Install signed builds and provision the Mac private TLS identity. Start the Agent and confirm that Pairing is closed.
2. Open Devices on the Mac, enable pairing and check the registration, expiry, QR and assigned port. Start discovery on the phone and review the real Local Network consent prompt.
3. Select the intended Mac from the browser. Scan its invitation, then repeat one attempt by pasting text and providing the local hostname and port. Compare displayed codes and confirm on both screens. Confirm that the pair stays disconnected.
4. Quit and reopen both apps. Check that matching fingerprints and peer names persist. Confirm the same exact identity needs a new invitation and explicit approval on retry.
5. Reject a fresh request before approving. Let a second invitation expire. Confirm the devices never appear trusted from either attempt.
6. Revoke the peer while offline. Verify it remains revoked after reopening. Attempt another pair and check the denial. Confirm that Allow New Pairing and both approvals are needed to establish trust again.
7. Turn off pairing or stop the Agent while an approval is pending. Confirm the socket and the advertised service disappear and the pending phone cannot establish trust.
