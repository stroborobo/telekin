---
type: report
description: "The battery overlay is now a small 104 pt pill with only the Joy-Con picture and the battery ring, on public clear glass with a drawn rim; no private API."
created: 2026-11-07T16:50:50+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 8e6f5c7cd99aa6303037294d584cbfbe3fa28111
agent: claude/claude-sonnet-5-5
---

# Result

New snapshot of spec 1.1.1 (DD-20 public glass, DD-22 icon and ring only, DD-23 no VoiceOver label). Earlier reports of this version: `2026-11-06 1416 …`, `2026-11-06 1421 …`, `2026-11-06 1511 …`, `2026-11-06 1516 telekin build - overlay lifted in dark mode.md` (its private-API glass is replaced here). 203 tests green, `make app` builds. Not tried with a real Joy-Con.

- `Sources/Telekin/ConnectionOverlay.swift`: capsule 104 × 52 pt; `.glassEffect(.clear, in: .capsule)` without tint (`.regularMaterial` before macOS 26); the three rim layers exactly as in `UI.yaml` (outer 0.5 pt line, inner line inset 0.5 pt, glow; clipped to the capsule); icon box 30 pt high centred on the left round end (26 pt from the left edge); ring 35 pt / 3.5 pt stroke concentric with the right end; at level 0 the fill is a near-zero stroke whose round caps draw the red dot (seen in the capture); no text, `accessibilityHidden`. The panel hosts the SwiftUI view directly.
- Removed: `Glass`, `NSGlassEffectView`, the private `set_variant:` call, the dark-mode veil, the text lines, the accessibility label, the `--glass-sheet` probe and the variant argument of `--overlay-demo`.
- Captures: `probe/overlay-glass/public-clear-sheet.png` (real pill over white, black, #1a1a1a and the synthetic busy backdrop; light mode and dark mode; the empty-battery dot in dark mode). Paths of the files are in `probe/README.md`; the concept session can compare them with the system pill.
- Position: unchanged code path (centred under the status item, 10 pt below the menu bar); width is 104 now, not re-measured in pixels.

# Spec proposals

None.

# Questions

## Pill inside is darker than the spec's number
From: `UI.yaml` `connection_overlay.material.result` (inside about #4a4a4a over #1a1a1a in dark mode). In my capture the same window reads #222222 and the pill, at a point between icon and ring, #383838; over black #212121, over white #d8d8d8, light mode over #1a1a1a #6c6c6c. The spec says to use the values as given, so nothing was tuned.
- [ ] A: accept; judge at the live acceptance next to the system pill
- [ ] B: the spec's measurement point or macOS build differs; send me the point and I measure again

# Worth checking

- The sample is a 5 × 5 average at one point; the spec's luminance 74 may be a mean over the whole inside, which includes the icon and ring.
- Before macOS 26 the fallback is a plain `.regularMaterial` capsule with the same rim; untested (this machine runs the newer system).
- Without text, nothing but the ring colour says "low"; per DD-22 that is intended.
