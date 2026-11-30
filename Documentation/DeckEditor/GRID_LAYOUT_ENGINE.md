# Grid layout

Coordinates are zero-based. Supported rows and columns each range from 1 through 32. The standard grid presets contain 15, 32 and 64 cells. A resize preserves button IDs and coordinates. If any existing button falls outside the proposed dimensions, the model rejects the whole edit and explains how to make it fit.

The canvas keeps columns aligned with their true grid positions and scrolls when the minimum tile size exceeds the available width. At ordinary compact widths a four-column preset can still fit without changing the model coordinates.
