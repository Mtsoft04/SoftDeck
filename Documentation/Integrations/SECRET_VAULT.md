# Secret vault

The app reuses the existing non-synchronizing Keychain adapter with WhenUnlockedThisDeviceOnly protection and a separate integration namespace. SwiftData holds a typed credential reference. Replacement writes a new Keychain item, saves the revised definition and removes the former entry. The secure field never displays the saved value. Use it for secrets, including Basic credentials. A crash between Keychain and SwiftData operations can leave an unused Keychain entry.
