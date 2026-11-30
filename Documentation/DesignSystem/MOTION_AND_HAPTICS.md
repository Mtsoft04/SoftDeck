# Motion and haptics

`SDMotion` defines instant 80 ms, fast 150 ms, normal 250 ms, slow 350 ms, page 300 ms and success 400 ms. Components use short motion for pressed, state and theme changes. Native navigation keeps platform transitions. Progress has no per-value animation. Reduce Motion returns no animation across these custom effects.

`SDHapticFeedback` defines selection, three impact levels and success, warning and error. `SDPlatformHaptics` uses UIKit feedback generators on iOS and a no-op on macOS. The caller gates delivery through `SDHaptics.play(_:enabled:)`. The iOS app uses selection feedback for appearance changes only if the loaded application setting permits it. Reserve success feedback for a confirmed result. The gallery never issues native haptics for simulated action outcomes.

```swift
let haptics = SDHaptics(output: SDPlatformHaptics())
haptics.play(.selection, enabled: settings.hapticsEnabled)
```
