# Settings

| Section | Controls |
| --- | --- |
| General | Replay onboarding and instructions for per-app language |
| Appearance | System, Light, Dark, OLED |
| Deck Preferences | Preferred columns, button spacing, corner radius, titles, screen awake in fullscreen |
| Interaction | Haptic feedback and animations |
| Devices | Desktop Agent information |
| About | Application name, version, build and environment |
| About in Debug | Design System Gallery and its Deck Playground |

Appearance and interaction preferences commit to SwiftData. System defaults and accessibility preferences affect rendering. The saved column count is an upper preference constrained by the logical grid and available width. Screen awake defaults to off. Haptics are requested for successful local interactions where supported. The shell applies the animation preference in its presentation transaction and uses existing Design System motion preferences.
