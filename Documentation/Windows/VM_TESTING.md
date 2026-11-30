# Windows VM runtime checks

In the Windows guest, run this PowerShell command to check its operating-system architecture:

```powershell
[System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture
```

Transfer the matching ZIP and its SHA-256 receipt over an existing user-approved shared folder or file transfer channel. Verify the ZIP in Windows with `Get-FileHash -Algorithm SHA256 <path-to-zip>`. Extract the whole ZIP, then open **SoftDeck.Windows.exe** from the extracted folder. Start with a standard Windows account. The self-contained directory includes the desktop runtime.

1. Start the Agent from the Dashboard. Test Volume up, Volume down, Mute and Unmute against a known working playback endpoint.
2. Close the window and reopen it from the notification area. A second launch should be refused in the same session.
3. Use Emergency Stop from the tray, verify that the audio buttons become unavailable, then use Resume.
4. Quit from the tray. Reopen and confirm the initial state is Stopped.
5. Record the guest architecture, application version and results. Confirm English or Vietnamese labels and keyboard accessibility against the guest language.

The Windows LAN build supports QR pairing and resource control. To verify the native path, open Mobile connection, bind the private network interface, pair with matching codes, and select a locally shared test resource from iOS and Android. Verify the action in the Windows desktop application. Confirm revocation blocks the phone and Emergency Stop closes the listeners. Check that the test phone can reach the guest network before attempting the pairing.

ARM64 and x64 require separate native runtime evidence. An x64 executable running through ARM emulation does not establish x64 hardware support.
