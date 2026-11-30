# Icon system

`SDIconSource` supports an SF Symbol, a package asset, emoji or a user image reference. `SDIcon` accepts small, medium and large scale, font weight and rendering mode. It validates symbols through UIKit or AppKit and caches availability in a bounded cache. Missing symbols, assets and thumbnails use the system fallback. The package includes a sample mark asset for development examples.

```swift
SDIcon(.symbol("keyboard"), size: .large, weight: .semibold)
SDIcon(.asset("SampleDeckMark"))
```

Supply `SDImageProvider` through `\.sdImages` for user references. A provider should return an already available, appropriately sized thumbnail from a caller-owned cache. The component does not load files or decode images in its body. The icon is decorative by default. Interactive parents provide the name.

`SDActionAppearance.resolve(category:override:)` maps the Phase 02 `ActionCategory` to a symbol and swatch. An override changes presentation only.
