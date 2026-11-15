---
type: report
description: "Recording a chain on a gamepad now yields the right stick input (per stick), and no gamepad free stick can be a modifier."
created: 2026-11-15T18:35:37+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: dbe3c3aa1a31ca5192170039a1eadf344e3710b4
agent: claude/claude-sonnet-5-5
---

# Result

Fix run for the 1.2.0 review, follows `2026-11-15 1832 telekin build - gamepads through GameController.md` (version stays 1.2.0, the build number is the commit count).

1. `ChainRecogniser` tracks directions per stick id and rebuilds that stick's direction or free stick (Joy-Con: id nil, as before); a free stick before the last input is dropped by `stick == .free`, and `dropsFreeStick` follows the same rule.
2. `setChain` rejects any free-stick modifier (`stick == .free`), not only the Joy-Con's.

243 tests green (6 new: one direction, several directions, two sticks not merging, free-stick drop with warning, Joy-Con unchanged, gamepad free-stick modifier). The new recording and modifier tests fail against the old code (checked with the sources stashed). `make app` builds. Still untested on a gamepad.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The gamepad stick's free-stick press (`stick == .free`, with the stick id) only marks the stick as used; the direction presses decide the recorded input, as for the Joy-Con.
