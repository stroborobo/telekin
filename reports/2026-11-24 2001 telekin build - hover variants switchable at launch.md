---
type: report
description: "Telekin can be launched with parts of the mapping rows left out (tooltips, drag, context menu, switch, GeometryReader) to find the hover CPU cost live; without the flag nothing changes."
created: 2026-11-24T20:01:36+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Hover-cost variants, switched at launch. Follow-up to `reports/2026-11-24 1955 telekin build - hover churn not reproducible in tests.md` (question A). Not installed; tests (485 + 7) and `make check` green. Not run live: no window, no pointer.

Switches (`Sources/Telekin/UI/HoverVariants.swift`), read once at start, comma-separated:

| Name | Leaves out |
|---|---|
| `tooltips` | every `.help` in the row |
| `drag` | the row's `.onDrag` |
| `menu` | the row's `.contextMenu` |
| `switch` | the `Toggle` (AppKitSwitch); a 26x15 capsule of the same size stands in |
| `geometry` | the `GeometryReader` in `LayerList` (fixed 1000 pt width for the columns, so layout differs slightly) |
| `all` | all five |

Launch (quit Telekin first: `open` on a running app only brings it forward and ignores the arguments):

```bash
open -a Telekin --args --hover-variants=tooltips
open -a Telekin --args --hover-variants=drag,menu
open -a Telekin --env TELEKIN_HOVER_VARIANTS=all
```

Replace the list per variant; no argument or variable means normal behaviour. The settings file is not read or written differently. Accessibility grant: the app is the same signed bundle at the same path, so the grant should survive (inferred from how macOS ties it to bundle and signature; not tested here). A normal start afterwards (`open -a Telekin`) is the unchanged app.

Only the Settings rows are affected, not the sidebar or menu-bar parts.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Switches live in the shipped code, not in a debug build, because the measuring runs on the installed app; marked `TODO(refactor)` to remove after the session.
- The `switch` and `geometry` variants change look slightly (stand-in capsule does not toggle on click; fixed column width); that is intended for measuring only.
- Measure each variant with the same pointer path and a quiet Mac; one switch at a time, then `all`.
