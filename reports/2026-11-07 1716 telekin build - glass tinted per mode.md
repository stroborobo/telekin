---
type: report
description: "The battery overlay glass has a faint white tint (lighter in light mode) and no dark line round the ends in light mode."
created: 2026-11-07T17:16:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: b03f55503be57c08fb7e7174db4d858560d6086c
agent: claude/claude-sonnet-5-5
---

# Result

New snapshot of spec 1.1.1 (glass tint per mode, light-mode rim). Earlier reports of this version: `2026-11-07 1650 telekin build - overlay as icon and ring on public glass.md` and the 2026-11-06 ones named there. 203 tests green, `make app` builds. Not tried with a real Joy-Con.

- `ConnectionOverlay.swift`: `.glassEffect(.clear.tint(.white.opacity(t)), in: .capsule)` with t = 0.05 in dark mode, 0.25 in light mode (from the view's `colorScheme`); the outer rim line is white 36 % / white 0 % / white 30 % in light mode, unchanged in dark mode. Everything else as before.
- Captures: `probe/overlay-glass/public-clear-tint-sheet.png` (real pill over white, black, #1a1a1a and the synthetic busy backdrop; top row light, bottom row dark); numbers in `probe/README.md`.

# Spec proposals

None.

# Questions

## Measured lightness differs from the spec's numbers
From: `UI.yaml` `connection_overlay.material.result`. On my plain backdrops (screencapture values, point between icon and ring, 5 × 5 average): dark mode over #1a1a1a (reads #222222) #6e6a7d, over black #615c70, over white #c9c5d8; light mode over #1a1a1a #a19caf. The spec's #4a4a4a refers to a window with light text behind, and 65 / 150 to the forest recording; I had neither backdrop, so I could not check those, and the values were used as given. The reading also has a purple cast, probably the icon's glow inside the sample.
- [ ] A: accept; Bo judges next to the system pill
- [ ] B: tell me the backdrop to reproduce (the forest recording frame or an image) and I measure against it

# Worth checking

- The tint made the plain-backdrop reading brighter than the untinted #383838 from the previous run, as the spec expects it to depend on what is behind.
- The tint switches with the system appearance read when the view is built; a mode change while the pill is up (4 s) is not followed until the next overlay.
