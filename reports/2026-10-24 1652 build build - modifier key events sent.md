---
type: report
description: "Key combos now go out with their modifiers as own modifier key events, so release-driven switchers like Claude Desktop's session overlay stay open while the button is held."
created: 2026-10-24T16:52:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: 2a4b8732ae8b0704474aec89963cacfbce07a129
agent: claude/claude-sonnet-5-5
---

# Result

Key combos now go out with their modifiers as own modifier key events, so release-driven switchers like Claude Desktop's session overlay stay open while the button is held.

- Core: `KeyStroke.events(down:)` in `Sources/TelekinCore/KeyCombo.swift` gives the ordered events (press fn, control, option, shift, command, then the key; release the key, then modifiers reversed), with the flags in effect after each. 3 new tests in `KeyStrokeTests.swift`, written first (red on compile, then green). 168 tests green, `make app` builds.
- Shell: `ActionOutput.key` posts these events; modifier events are `flagsChanged`, all carry the Telekin marker (the recording tap only looks at keyDown, so they are never recorded).
- Plan extended in place (round 4) in `tasks/plan.md` and `tasks/todo.md`; the earlier rounds were all finished.
- Not verified on hardware: that ⌃⇥ held on a button keeps Claude Desktop's overlay open and closes on release (needs Bo; synthetic `flagsChanged` from a keyboard-event CGEvent is the risk).

# Spec proposals

None.

# Questions

## Modifier held on a real keyboard at the same time
From: `Telekin - Spec.allium`, rule InputPressedAsTrigger ("Not decided"). Currently each event's flags are explicit, so a real held modifier is neither added nor cleared.
- [ ] A: leave as is
- [ ] B: merge the real keyboard's flags into Telekin's events

## Two held inputs sharing a modifier
From: same rule. Releasing one sends the modifier up while the other still holds it.
- [ ] A: leave as is (rare)
- [ ] B: count holds per modifier and release on the last

# Worth checking

- Modifier key codes are the left-hand ones (fn 63, control 59, option 58, shift 56, command 55); decided by me, the spec names no codes.
- Modifiers that the layout adds for a character (Shift for German `/`) are sent as own events too, same as the combo's own.
- No `probe/` was used; the sequence is covered by unit tests only, and the posting itself is untested without a grant.
