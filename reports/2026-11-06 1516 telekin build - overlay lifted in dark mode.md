---
type: report
description: "In dark mode the battery overlay is now a milky mid-grey pill instead of a dark one, as the system pill is."
created: 2026-11-06T15:16:17+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: c99dab784b30136cef5ccbd324e742df32618905
agent: claude/claude-sonnet-5-5
---

# Result

New snapshot of spec 1.1.1 (measured dark-mode lightness of the system pill). Earlier reports of this version: `2026-11-06 1416 telekin build - overlay looks like the system pill.md`, `2026-11-06 1421 telekin build - snapshots no longer show windows.md`, `2026-11-06 1511 telekin build - frosted glass and backdrop captures.md` (its dark-mode question is answered here). 203 tests green, `make app` builds. Not tried with a real Joy-Con.

- Dark mode over a window of #1a1a1a: the pill reads #5e5e5e in a `screencapture` (spec: about #505050–#606060); the window itself reads #222222 in the same capture, so the numbers are in capture values. Before: #3c3c3c, the "too dark" case.
- How: `Glass` draws the glass in the light appearance (`glass.appearance = .aqua`, content keeps the system appearance), which gave #a0a0a0 in both modes; in dark mode `ConnectionOverlayView` adds a black veil (`darkVeil` = 0.47) behind the content. 0.45 gave #616161, 0.47 gives #5e5e5e. Light mode is unchanged.
- Tried and dropped before: other variants (0, 1, 3, 4, 9, 12 all #383838–#3c3c3c in dark mode), `NSGlassEffectView.tintColor` (no visible effect).
- Other backdrops, dark mode: white #919191, black #585858, busy synthetic about #737465; light mode: white #f3f3f3, black #969696, #1a1a1a #a0a0a0.
- Captures (synthetic backdrops only, committed): `probe/overlay-glass/final-sheet-1511b.png` (top row light, bottom row dark: white, black, #1a1a1a, busy), numbers in `probe/README.md`.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The veil is a black layer over the glass in dark mode: the faint ghost of the window's icons is still visible through it (seen in the busy capture), but I did not compare it with the system pill's ghost.
- Rim and shadow come from the glass as before; not re-measured.
- The busy backdrop is synthetic, as before.
- `darkVeil` (0.47) is a measured pick for one backdrop (#1a1a1a); on other dark backdrops the pill lands at #585858 (black) and about #5e5e5e (#1a1a1a), both in range.
