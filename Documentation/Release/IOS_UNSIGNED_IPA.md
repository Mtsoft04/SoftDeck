# iOS unsigned IPA

Run `Scripts/build-ios.sh device Release` and `Scripts/package-ipa.sh <iphoneos-app> <output>`. The archive contains `Payload/SoftDeck.app` from the arm64 iPhoneOS build. Verification checks the Mach-O device platform, iOS 17 minimum, Info.plist, privacy manifest, executable and unsigned state after extracting. The separately named Simulator ZIP is for CoreSimulator.
