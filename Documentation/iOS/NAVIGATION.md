# Navigation

`AppRootView` selects loading, startup recovery, onboarding or the shell. The shell uses the Design System tab component on compact-width devices and a native balanced split view with sidebar on regular-width devices. Each tab keeps its own typed navigation stack during the scene lifetime. Scene storage records the selected tab. Detail paths and modal drafts are transient.

```mermaid
flowchart TD
    Bootstrap -->|failure| Recovery
    Recovery -->|retry| Bootstrap
    Bootstrap -->|first run| Onboarding
    Bootstrap -->|returning| Shell
    Onboarding -->|finish or skip| Shell
    Shell --> Deck
    Shell --> Profiles
    Shell --> Devices
    Shell --> Settings
    Deck --> Fullscreen
    Deck --> TileEditor
    Profiles --> ProfileDetail
    Profiles --> ProfileEditor
    Devices --> DeviceDetail
    Devices --> AgentInformation
    Settings --> OnboardingReplay
    Settings --> DebugGallery
```

`AppRoute` carries typed identifiers. `ShellModal` allows a single typed presentation at a time. The root maps modal state to either the native sheet or the full-screen cover. Profiles and Devices push detail routes. Programmatic switches close the active modal when needed. The app reserves typed routes for later URL integration.
