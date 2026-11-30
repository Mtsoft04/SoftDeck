# Theme system

`SDThemeMode` offers System, Light, Dark and OLED Black. A new manager defaults to Dark. System resolves from the presentation's current native color scheme. OLED uses a black-based palette with native dark controls. `SDThemeEnvironment` injects resolved semantic colors and the native scheme request. Its animation respects Reduce Motion and its palette reads the system contrast level.

```swift
@State private var theme = SDThemeManager(store: SDDefaultsThemeStore(defaults: .standard))

var body: some View {
    SDThemeEnvironment(manager: theme) {
        SDThemePicker(manager: theme)
    }
}
```

Appearance is a local presentation preference persisted per app through `SDThemePreferenceStore`. The two running apps use an injected UserDefaults adapter. This keeps appearance available at first render and avoids changing the Phase 02 in-memory repository's lifecycle. The iOS appearance picker reads the separate haptics preference through the existing application settings use case. A nil store gives isolated previews and gallery instances. Unknown stored modes fall back to the manager's default.
