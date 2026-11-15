---
type: report
description: "Chips show only the input's symbol (bigger, shorter), menus show symbol and name, and a mapping row no longer gets cut off in a narrow window."
created: 2026-11-15T19:43:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 2473dafc893c05fe0c64e2d40c76480c7aaa558b
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up run to `2026-11-15 1910 telekin build - gamepad picture in the overlay.md` (and the gamepad reports before it). Version stays 1.2.0; the build number is the commit count.

- Chips: `Chip(input:on:)` shows the SF Symbol alone at the chip's text size (was caption size plus the full name); the name is the tooltip and accessibility label; an input without a symbol shows its name as text. Joy-Con symbols come from a fixed table in core (`symbol(of:on:)`, `l.*`/`r.*` by side, as in UI.yaml); a gamepad's come from the device (`DeviceLabels`). The recording sheet, layer titles and rows use it. Menus show symbol and name.
- Layout bug: the row columns forced the chain wide enough for the longest chain (estimated from name lengths) plus a fixed minimum for the action, so in a narrow window the row was wider than the window and was centred and clipped on both sides. Chains are now estimated from the symbol chips, and the chain column is capped so chain plus action never exceed the free width.
- 246 tests green (3 new: symbol table, none without symbol, gamepad from the device); `make app` builds. A new snapshot case `device-narrow` (640 pt wide, Joy-Con rows with a modifier chain) shows symbols at the larger size and nothing cut off. **Not checked** with a gamepad: no device here, so a chain of three gamepad chips at the width Bo saw is untested; the symbols themselves (names such as `zr.rectangle.roundedtop`, `l.joystick.press.down`) come from the spec and were not each verified to exist on this macOS.

# Spec proposals

None.

# Questions

None.

# Worth checking

- When the window is narrower than chain + action minimums (action floor 250 pt), the action column can still be tight; the row no longer grows past the window, but a very narrow window may squeeze the action. Not tested below 640 pt.
- The left Joy-Con's four direction buttons (Up/Down/Left/Right) have no symbol in the spec table and keep their names as text.
- A gamepad input shows its name as text until the device connected once in this run (no labels yet); same as before.
