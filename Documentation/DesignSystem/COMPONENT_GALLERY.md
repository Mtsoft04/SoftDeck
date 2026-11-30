# Component Gallery

On iOS or macOS, open Settings in a Debug build and select **Design System Gallery**. The gallery owns an isolated appearance manager. Light, Dark, System and OLED modes can be explored without writing the app preference. Staging and Release omit the entry point and gallery code.

The gallery includes tokens, semantic colors, scaled text, radius examples, icon fallbacks, buttons and inputs, feedback, cards, device and profile states and a reduced-motion example. It labels its fixtures as sample data.

Open **Deck Playground** and use **Options** to set dimensions, choose a 15/32/64-slot preset, switch fixed column behavior, change spacing and radius, change appearance or shape and test the first tile in all presentation states. Toggle editing to see edit intent separate from activation. The only output is the sample interaction message. Large text preview uses an accessibility size in the tile region. Previews also demonstrate Light, Dark, OLED, accessible text and sample loading and error states.


## Simulator captures

These screenshots come from XCTest on the iOS 27.0 simulator runtime.

- [iPhone 17 gallery in Light mode](Screenshots/iphone-gallery-light.png)
- [iPhone 17 Deck Playground in OLED Black](Screenshots/iphone-playground-oled.png)
- [iPad Pro landscape with large text and editing on](Screenshots/ipad-playground-accessible.png)
