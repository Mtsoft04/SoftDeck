# Color system

`SDBrandColor` preserves Primary #6366F1, Secondary #8B5CF6, Accent #06B6D4, Success #22C55E, Warning #F59E0B and Danger #EF4444. Brand fills should use `SDRGB.readableForeground`, which chooses black or white by relative luminance contrast.

`SDTheme.palette[role]` returns six-digit sRGB values. `SDTheme[role]` returns the corresponding SwiftUI color. Use roles for backgrounds, three surface levels, separators, text hierarchy, disabled text, focus, selection and feedback.

| Surface | Light | Dark | OLED |
| --- | --- | --- | --- |
| Background | #F8FAFC | #0D1017 | #000000 |
| Surface | #FFFFFF | #161B25 | #0A0A0A |
| Elevated | #F1F5F9 | #202633 | #141414 |
| Interactive | #E2E8F0 | #2A3242 | #242424 |

Muted and secondary roles use adjusted values so normal text and semantic status colors meet 4.5:1 across these surfaces. The focus role targets at least 3:1 against those surfaces. Increased Contrast strengthens foregrounds and borders. Disabled text uses its own role. Gradient and image tiles put text on an opaque semantic plate. Tests verify the specified pairs. [W3C WCAG 2.2 contrast minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
