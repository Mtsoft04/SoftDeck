# Launch at login

The Settings actions call `SMAppService.mainApp` after explicit user input. UI status is read back from macOS, with Disabled, Enabled, Approval required and Unavailable mappings. Bootstrap and foreground refresh only read status. The Agent holds no separate Boolean that can drift from launch registration.

For distribution testing use a stable, correctly signed copy installed in Applications and open System Settings → General → Login Items to review approval. Confirm enable, disable and subsequent login manually. Development signing or a moving build bundle can affect OS registration. [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice)
