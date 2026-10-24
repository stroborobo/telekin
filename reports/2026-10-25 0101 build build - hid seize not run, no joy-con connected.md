---
type: report
description: "The HID seize experiment was not run: both Joy-Cons are paired but not connected, so there was nothing to read from."
created: 2026-10-25T01:01:26+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: 8b1e75c41e11e48697694703b24776ac5f8f6972
agent: claude/claude-sonnet-5-5
---

# Result

Nothing was measured: no Joy-Con is connected, so the seize experiment did not start. Follow-up to `2026-10-25 0000 Telekin - sidebar collapse fixed, installed`.

- `system_profiler SPBluetoothDataType` lists Joy-Con (L) (`AA:BB:CC:DD:EE:01`, PID 0x2006) and Joy-Con (R) (`AA:BB:CC:DD:EE:02`, PID 0x2007) under *Not Connected*.
- `ioreg` shows no `IOHIDDevice` with vendor 0x057E (1406). Only Apple (76) and other vendors are present.
- As ordered, nothing was done to wake or connect them. No probe code was written, no process started, nothing in `Sources/` or `probe/` changed.
- Bo's installed Telekin (`/Applications/Telekin.app`, pid 60373) is running. It had no Joy-Con to read either, so it could not have interfered; whether its mode switching disturbs a seize is therefore still unknown.

To run it: connect one Joy-Con (a press on its sync/home button wakes it, which someone must do) and tell the builder session to start again. The plan is unchanged: reader A as in `JoyConHID.swift` (IOHIDManager, `kIOHIDOptionsTypeNone`, input report callback, `[0x03, 0x30]` subcommand for full mode), seizer B with `kIOHIDOptionsTypeSeizeDevice` held ~5 s, closed cleanly and killed, plus the reverse order.

# Spec proposals

None.

# Questions

## Who connects the Joy-Con?
From: the task. Both Joy-Cons are asleep and Bo is away.
- [ ] A: wait until Bo connects one (press its sync button), then rerun
- [ ] B: allow waking it by a Bluetooth connect from the command line (not done, not allowed by the task)

# Worth checking

- Stopped at the first condition of the task ("if no Joy-Con is connected or it is asleep, stop and report that"); no workaround tried.
