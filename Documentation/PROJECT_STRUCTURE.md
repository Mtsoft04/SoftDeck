# Project structure

```text
SoftDeck/
├── .github/workflows/ci.yml
├── .gitignore
├── .swiftformat
├── .swiftlint.yml
├── Apps/
│   ├── SoftDeck-iOS/
│   │   ├── App/
│   │   ├── Configuration/
│   │   ├── Features/{Home,Navigation}/
│   │   ├── Resources/
│   │   ├── SoftDeck-iOS.xcodeproj/
│   │   └── Tests/{Unit,UI}/
│   ├── SoftDeck-macOS/
│   │   ├── App/
│   │   ├── Configuration/
│   │   ├── Features/{Settings,Status}/
│   │   ├── Resources/
│   │   ├── Services/
│   │   ├── SoftDeck-macOS.xcodeproj/
│   │   └── Tests/{Unit,UI}/
│   └── SoftDeck-Windows/
│       ├── SoftDeck.Windows.Core/
│       ├── SoftDeck.Windows.App/
│       ├── SoftDeck.Windows.Tests/
│       └── SoftDeck.Windows.slnx
├── Config/{Base,Debug,Staging,Release}.xcconfig
├── Documentation/
│   ├── Architecture/ADR/
│   ├── DesignSystem/
│   ├── Windows/
│   ├── PHASE_16_REPORT.md
│   ├── PHASE_03_REPORT.md
│   └── PHASE_02_REPORT.md
├── Packages/
│   ├── SoftDeckActions/
│   ├── SoftDeckCore/
│   ├── SoftDeckDesignSystem/    # Tokens, themes, components, deck and gallery
│   ├── SoftDeckModels/
│   ├── SoftDeckNetworking/
│   ├── SoftDeckSecurity/
│   ├── SoftDeckStorage/
│   └── SoftDeckUtilities/
├── Scripts/
├── SoftDeck.xcworkspace/
├── CHANGELOG.md
└── README.md
```

Module responsibilities and dependency directions are recorded in [the package graph](Architecture/PACKAGE_DEPENDENCIES.md).

Each package has a `Package.swift`, `Sources/<Module>/` and `Tests/<Module>Tests/`. Each project owns its shared scheme, target membership and app Info.plist. Workspace project references are relative to the workspace and local package references are relative to each project. `Config/` holds shared build settings. `Scripts/` holds executable entry points and their Simulator selection helper.
