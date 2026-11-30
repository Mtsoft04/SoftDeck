# Typography

Use `SDTypography` or the `.sdTypography(...)` modifier. The scale includes large title, title 1 through 3, headline, body, callout, subheadline, footnote, caption, button label and monospaced technical text. All styles use the system font. Text and SF Symbol sizing follow semantic styles or scaled metrics.

Use button label for controls and technical text for concise values such as version and color codes. At accessibility sizes, tiles remove title and subtitle line limits and the adaptive grid allows wider cells. Tile accessibility metadata retains the full title at every size.

```swift
Text("Connection").sdTypography(.headline)
Text("1.0.0").sdTypography(.technical)
```
