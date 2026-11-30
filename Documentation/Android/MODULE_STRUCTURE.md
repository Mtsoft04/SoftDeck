# Module structure

`app` contains Compose screens, navigation, the ViewModel, Room, Android Keystore, NSD and the Storage Access Framework integration. `core` contains workspace models and validation, archive cryptography and wire contract helpers. Dependency direction is app → core. The Swift and Windows builds use their own toolchains.
