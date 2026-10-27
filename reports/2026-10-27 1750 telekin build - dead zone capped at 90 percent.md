---
type: report
description: "The dead zone slider ends at 90 % and moves in steps of 5; a saved value above 90 now reads as 90, so the stick can no longer go silently dead."
created: 2026-10-27T17:50:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: a446b1639b919f68cd7a9c712936061db9b1b79a
agent: claude/claude-sonnet-5-5
---

# Result

The dead zone slider ends at 90 % and moves in steps of 5; a saved value above 90 now reads as 90.

- Core: `Config.maxDeadZonePercent = 90`, `deadZoneStepPercent = 5`; `SetDeadZone` accepts `0…90` only (`Reducer.swift`); `SettingsFile.load` clamps a stored value above the cap; a value between steps (17) loads unchanged. Tests first, 178 pass (`make test`).
- UI: `ControllerSettings.swift` slider range `0…90`, setter snaps to 5, VoiceOver moves one step (`Config.snappedDeadZone`, `steppedDeadZone`, tested). `make app` builds.
- Not done: the Stick block was not looked at on screen, and VoiceOver was not tried.
- Plan appended to `tasks/plan.md` / `tasks/todo.md` (tasks 32–34); the old plan was not overwritten.

# Spec proposals

None.

# Questions

None.

# Worth checking

- 👉 Bo: look at the Stick block (slider ends at 90, thumb snaps to 5) and try VoiceOver on it (up/down = 5).
- Slider has no `step` (UI.yaml says "step 5"): on macOS 26 a `step` draws a tick per step (earlier report "dead zone slider without tick marks"); snapping in the setter gives the same behaviour without ticks.
- The clamp happens at load in `SettingsFile`, not in `KnownDeviceType.init`; the file is rewritten with 90 at the next save.
- A stored value between steps (e.g. 17) stays; VoiceOver moves it to the next step in that direction.
