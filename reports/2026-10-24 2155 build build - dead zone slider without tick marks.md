---
type: report
description: "The dead-zone slider no longer draws 101 tick marks on macOS 26; it still moves in whole percent and VoiceOver adjusts by 1 %."
created: 2026-10-24T21:55:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

The dead-zone slider has no tick marks any more (`ControllerSettings.swift`, main `61e8909`). Follow-up to `reports/2026-10-24 2140 build build - slider cost already gone with lazy rows.md`.

Screenshots of the Stick block (probe window, release bundle, macOS 26):

| Variant | Result |
|---|---|
| `step: 1` (as before) | ~100 tick marks |
| `step: 1` with `tick:` returning a tick only at 0/25/50/75/100 | still the full row of ticks; a closure returning `nil` for every value changed nothing either, so `tick:` does not remove the step ticks (it also showed the new initializer's label as a second "Dead zone"); needs `#available(macOS 26)` as the package targets macOS 14 |
| no `step`, setter rounds to whole percent | clean slider, no ticks (taken) |

- Whole percent: the binding's setter rounds (`Int($0.rounded())`) and the getter returns the stored integer, so the thumb snaps while dragging.
- VoiceOver: without `step` it would adjust in larger jumps, so `accessibilityAdjustableAction` moves by 1 % (clamped 0…100); label and "N percent" value are unchanged. Not checked with VoiceOver itself, only that it builds and renders; no unit test, it is view code.
- First opening, 12 rows: 237–253 ms, same as before (the footer is not built at the opening with lazy rows, so the slider variant cannot show there).
- The one-frame deferral is not needed and not applied.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Try VoiceOver on the slider: up/down should change the value by 1 %.
- Dragging with the mouse: the value should still land on whole percents.
