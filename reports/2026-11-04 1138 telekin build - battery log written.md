---
type: report
description: "Telekin now appends battery level, charging and disconnect lines to ~/Library/Logs/Telekin/battery.log so you can see when a Joy-Con died."
created: 2026-11-04T11:38:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 087a1edc4bba37365f650eb811971a778eeb5a66
agent: claude/claude-sonnet-5-5
---

# Result

Telekin now appends battery level, charging and disconnect lines to `~/Library/Logs/Telekin/battery.log`.

- Tasks 35–38 in `tasks/todo.md` are done; `make test` passes (188 tests, 6 new in `Tests/TelekinCoreTests/BatteryTests.swift`), `make app` builds.
- Core: `JoyConLayout.decodeBattery` (JoyConDecoder.swift), `BatteryLog` and `appendLine` (`Sources/TelekinCore/BatteryLog.swift`). Shell: `JoyConHID` passes each full report and each disconnect through them. No change to the reducer, `AppState` or the settings file.
- A line is written for a changed level or charging flag, and for each disconnect. A reading after a reconnect is logged again because the disconnect line is the last one. Simple reports add nothing.
- Line format: `2026-11-04 12:00:00  Joy-Con (R)  level 6, charging no`, or `…  disconnected`.
- Not verified on hardware: nothing was run against a real Joy-Con, so the file was never written by the app. The decoder is tested with the byte measured on 2026-10-22 (`0x6e`, level 6). 👉 Bo: with a Joy-Con connected, `tail -f ~/Library/Logs/Telekin/battery.log` should show one line on connect, none while the level holds, one on disconnect.
- The left Joy-Con's battery byte position is untested (protocol notes put it at the same place).

# Spec proposals

## Line layout
- Where: `Telekin - Spec.allium`, battery diagnostics comment in the device-connect rule.
- Proposal: name the layout, e.g. `YYYY-MM-DD HH:MM:SS  <device type>  level N, charging yes|no` and `…  disconnected`.
- Reason: the spec gives the contents but not the layout; the build chose the one above.

# Questions

## Two Joy-Cons of one device type
From: `Telekin - Spec.allium`, battery diagnostics comment. The log compares per device type. With two physical Joy-Cons of one type, their levels share one comparison, and each disconnect writes a line although the type stays connected.
- [ ] A: keep per device type, as written
- [ ] B: compare per physical device once individual devices exist (spec excludes them for now)

# Worth checking

- Line layout (above): decided per the Decision rules as an open point.
- The last line is kept in memory, not read back from the file (the spec says Telekin never reads it), so the first report after an app start is logged once even if equal to the last line in the file.
- A failed write is only reported through the app log, never shown or fatal: diagnostics must not block input.
- Task 36's rule test and its code were written in the same step, so no separate red run was observed for it; Task 35 was red first.
