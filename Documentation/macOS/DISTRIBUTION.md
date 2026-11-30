# Distribution options

The project currently uses automatic signing configuration, bundle ID com.softmanh.softdeck.agent and local ad-hoc verification. No team or release certificate is bundled. Hardened Runtime and App Sandbox are not enabled by the project. Keep them under explicit distribution review. The local build is not an App Store submission or a notarized package.

A direct-distribution candidate needs Developer ID Application signing, Hardened Runtime, notarization and actual Gatekeeper testing. A Mac App Store candidate needs App Sandbox and a review of application scanning and future accessibility/automation scope under its permitted model. No distribution option has been selected. [Apple distribution options](https://developer.apple.com/macos/distribution/), [Apple distribution preparation](https://developer.apple.com/documentation/xcode/preparing-your-app-for-distribution)
