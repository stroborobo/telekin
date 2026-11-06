---
type: report
description: "The debug snapshot mode no longer shows any window on screen or takes focus; the 34 snapshot images are unchanged."
created: 2026-11-06T14:21:41+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 32ea3e59816bc51b2f7245a394f061c4566f002d
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up run to `2026-11-06 1416 telekin build - overlay looks like the system pill.md` (review finding: `Telekin --snapshot` showed a window per case). It now renders without ordering any window front, so nothing appears and Bo's focus stays, as `Telekin - UI.yaml` `previews.rendering` requires. No behaviour of the shipped app changed.

- Change: `Sources/Telekin/Snapshots.swift`, `Snapshots.run`: removed `window.orderFrontRegardless()`; the window (kept for the toolbar and sidebar layout) is only laid out (`layoutSubtreeIfNeeded`) and drawn with `cacheDisplay`.
- Images: all 34 PNGs of a run before and after the change are byte-identical (`cmp`), light and dark.
- On-screen check: full-screen `screencapture` every 8 s during the whole run (about 31 s); two of the captures were viewed, none showed a Telekin window; the other captures were not viewed. The captures and both image sets were deleted afterwards (they show Bo's desktop).
- `--glass-sheet` and `--overlay-demo` unchanged (non-activating panels).

# Spec proposals

None.

# Questions

None.

# Worth checking

- Only two of the six full-screen captures were looked at; a window shown for under 8 s between captures could have been missed. A never-ordered-front window cannot appear, and the images match, so the risk is low.
