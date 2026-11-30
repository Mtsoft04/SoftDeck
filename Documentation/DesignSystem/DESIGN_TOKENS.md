# Design tokens

| API | Values or purpose |
| --- | --- |
| `SDSpacing` | 2, 4, 8, 12, 16, 24, 32, 48 and 64 pt |
| `SDSize` | 14, 20 and 28 pt icon sizes, scalable by text style. Touch target 44 pt, preferred deck minimum 72 pt, default grid gap 12 pt, readable width 680 pt, gallery width 960 pt |
| `SDControlSize` | Small, medium and large minimum heights of 44, 48 and 56 pt |
| `SDRadius` | 6, 10, 16 and 24 pt, with capsule and circle helpers or native shapes |
| `SDBorder` | 1 pt regular and 2 pt emphasis |
| `SDOpacity` | Pressed emphasis, image treatment and shadow levels |
| `SDShadow` | Shared elevation blur and offset |
| `SDTypography` | Semantic system text styles |
| `SDMotion` | Named motion durations and Reduce Motion resolution |

`DeckSpacing` remains available for prior callers. Its values now forward to the shared scale.
