---
type: report
description: "The battery overlay glass is now the frosted variant (a light grey slab, one thin rim), and the two text lines sit 16 pt apart."
created: 2026-11-06T15:11:41+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 05782975500a0a42e014937d1bcd4827621c70ee
agent: claude/claude-sonnet-5-5
---

# Result

New snapshot of spec 1.1.1 (glass now "frosted and lifted", text baselines 16 pt apart, captures over three backgrounds). Earlier reports of this version: `2026-11-06 1416 telekin build - overlay looks like the system pill.md` and `2026-11-06 1421 telekin build - snapshots no longer show windows.md`. 203 tests green, `make app` builds. Not tried with a real Joy-Con; Bo's live check is still the acceptance.

- `Glass.systemPillVariant`: 15 → 0 (frosted, blurred, veiled light grey, one thin rim). 2, 5, 7, 8, 10 and 16 look identical; 0 is the lowest number.
- Text: both lines are 16 pt high frames of 12 pt text, so the baselines are 16 pt apart (from the code, not measured in pixels).
- Debug probe: `Telekin --overlay-demo <name> <level> <light|dark> [white|black|photo] [variant]` puts the real pill over a backdrop panel just below the menu bar. The "photo" is a seeded synthetic image of blobs and lines (no photo at hand), so the busy case is only a stand-in.
- Captures (committed, synthetic backdrops only): `probe/overlay-glass/final-sheet.png` is the shipped build over white, black and the busy backdrop, light mode left three, dark mode right three (level 2, red ring); `cmp-a.png` (variants 0 and 2) and `cmp-b.png` (9 and 3) compare candidates. The concept session can compare them with its captures of the system pill.
- Earlier numbers (size 235 × 52 pt, 10 pt gap, centred under the status item, ring size and position) are unchanged: layout code was not touched.

# Spec proposals

## Dark mode over a black background
- Where: `Telekin - UI.yaml`, `connection_overlay.material`.
- Proposal: say what the pill should look like in dark mode over black (now: a dark slab with a faint rim, as every variant is), or name the appearance the captures are judged in.
- Reason: "a lighter slab over a dark window" holds in light mode only; "visible as a pill over any background" is borderline in dark mode over pure black.

# Questions

## Dark mode over black
From: UI.yaml `connection_overlay.material`. In dark mode over black the pill is dark with a faint rim; a white tint (0.2 and 0.45, `NSGlassEffectView.tintColor`) changed nothing visible, so I dropped it.
- [ ] A: accept it (the system pill may do the same in dark mode)
- [ ] B: if the system pill is lighter there, a manual light fill behind the glass in dark mode is the next thing to try

# Worth checking

- Variant 0 chosen among look-alikes (open point, DD-20); `Glass.systemPillVariant` switches it.
- The tint attempt was removed again, so no unproven code ships.
- The busy backdrop is synthetic; judge the photo case against the system pill's behaviour on a real photo.
