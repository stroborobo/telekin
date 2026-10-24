---
type: report
description: "The Settings sidebar now has a fixed width of 200 pt: the divider can neither collapse nor resize it."
created: 2026-10-24T22:55:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: eb56171 (vault a72cb6b)
agent: claude/claude-sonnet-5-5
---

# Result

The sidebar no longer moves at all: fixed width 200 pt (`.navigationSplitViewColumnWidth(200)`), commit `6275559`. Previous report: `2026-10-24 2245 build build - sidebar always visible.md`.

Bo's feedback: with the previous build the sidebar could still be dragged to 180 pt and a further drag collapsed it, and he wants it static, also in width. The probe (`setPosition` on the divider) had only tried one drag, and 180 pt was the minimum, not a fixed width. Now `setPosition(0)` and `setPosition(300)` both leave the sidebar at 200 pt (probe on the app bundle, invisible window); `canCollapse` is false, the toolbar toggle is gone. A real mouse drag was again not tried; if the installed build still collapses, check that it contains this commit.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The spec says only "collapsible: false"; the fixed width is Bo's wish from chat (not in UI.yaml).
