# Component library

| Family | Public APIs | Behavior |
| --- | --- | --- |
| Controls | `SDButton`, `SDIconButton`, `SDDeckButton` | Native buttons, semantic sizes and focus/pressed styling. Loading disables activation. Apply native `.disabled(...)` for external state. Supply an accessible label for an icon-only button. |
| Inputs | `SDTextField`, `SDTextEditor`, `SDSearchField`, `SDToggle`, `SDPicker`, `SDSegmentedControl` | Bindings drive native keyboard and focus behavior. Use `SDFieldHelp` for helper and validation text on the form controls. |
| Containers | `SDCard`, `SDSection`, `SDPanel`, `SDDivider` | Semantic surfaces, optional card tap action, section accessibility traits, elevation and separators. |
| Feedback | `SDToast`, `SDAlert`, `SDBanner`, `SDBadge`, `SDStatusIndicator`, `SDProgressBar`, `SDSpinner`, `SDSkeleton`, `SDEmptyState`, `SDErrorState` | Informational, success, warning and error treatment. Use the alert modifier on the presenter. The caller owns toast visibility and dismissal. |
| Devices | `SDDeviceCard`, `SDConnectionIndicator`, `SDDeviceStatusBadge` | Render a supplied `SessionState` and optional device description without initiating a connection. |
| Profiles | `SDProfileCard`, `SDProfileSelector`, `SDProfileBadge` | Render `SDProfilePresentation` and use a typed profile ID for selection. |
| Navigation | `SDNavigationBar`, `SDTabBar`, `SDToolbar` | Style native navigation titles, tab selection and the primary toolbar item. Router/path and toolbar policy belong to the app. |
| Editing | `SDColorPicker`, `SDIconPicker`, `SDGridSelector`, `SDAppearanceSelector` | Select supplied values through bindings or validated layout callbacks. |

```swift
SDSection("Deck details") {
    SDTextField("Name", text: $name, placeholder: "Untitled")
    SDButton("Save", variant: .primary, leading: .symbol("checkmark"), loading: isSaving) {
        save()
    }
}
.modifier(SDAlert("Saved", message: "Deck settings saved.", tone: .success, isPresented: $showConfirmation))
```

Use status text with tones. Use explicit presentation metadata via `SDAccessibility` for long titles, context hints and test identifiers. Use live accessibility announcements sparingly for changes users need to hear.
