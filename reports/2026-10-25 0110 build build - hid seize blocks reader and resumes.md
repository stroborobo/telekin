---
type: report
description: "A seize by another process stops a non-exclusive HID reader and fails its SetReport with kIOReturnExclusiveAccess; reports resume by themselves when the seize ends, with no removal or match callback."
created: 2026-10-25T01:10:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: 8b1e75c41e11e48697694703b24776ac5f8f6972
agent: claude/claude-sonnet-5-5
---

# Result

A seize stops a non-exclusive reader and blocks its output too, but the reader resumes without reopening, and the only signal it gets is the error code of `IOHIDDeviceSetReport`. Follow-up to `2026-10-25 0101 build build - hid seize not run, no joy-con connected.md`; the probe is `probe/hid-seize/hidprobe.swift` (committed apart from this report).

Setup: Joy-Con (L), Bluetooth, macOS 26. Reader A as Telekin builds it (`IOHIDManager`, `kIOHIDOptionsTypeNone`, input report callback, `[0x03, 0x30]` for full mode), plus a harmless SetReport (device info `0x02`) every second to watch the output path. Seizer B opens with `kIOHIDOptionsTypeSeizeDevice`. Input Monitoring: both worked from the shell, no extra permission was asked or needed.

| Question | Observed |
|---|---|
| Reports for A during the seize | None. ~85/s of `0x30` before, 0 during, ~85/s after. The Joy-Con keeps its link; the reports are just not delivered. |
| A resumes by itself | Yes, within the next second after B's `IOHIDDeviceClose`, no reopen. Same when B is killed with SIGKILL (resumed ~0.5–1 s after the kill). |
| Removal callback, new match callback, report-callback error | No removal, no new match, no error in the report callback (it is just not called). Device-level and manager-level removal callbacks stay silent. |
| `IOHIDDeviceSetReport` of A during the seize | Fails with `0xe00002c5` (kIOReturnExclusiveAccess) every time. This is the only explicit signal; it ends with the seize (first `ok` is the first call after B releases). |
| B's return values | `IOHIDDeviceOpen(dev, seize)` and `IOHIDManagerOpen(manager, seize)`: `ok`, also with Telekin and A reading. `IOHIDManagerClose` on a manager that was never opened: `0xe00002cd`, harmless. |
| Extra permission | None needed beyond what the shell already had. |
| Reverse order (B seizes, then A opens) | `IOHIDManagerOpen` in A returns `0xe00002c5`, yet the match callback fires, the SetReport fails with the same code, and the input report callback still starts delivering by itself when B closes (first report at A's 5.3 s, the moment B closed). No reopen needed. |
| B sets simple mode (`0x3F`) while seizing | After B releases, A sees **no mode at all**: an idle Joy-Con in simple mode sends no input reports, so A gets neither `0x30` nor `0x3F` until a button is pressed (the `0x21` reply to its info request does not carry the mode). A cannot read the mode; it can only learn "something happened". |
| A switches back right away | Yes. With "first `ok` after errors → send `[0x03, 0x30]`", the SetReport returned `ok` in the same second as B's release and `0x30` flowed at ~82/s one second later. |

Reliable signal for Telekin: (1) a SetReport error `0xe00002c5`, or (2) a gap in reports while the link is up (for `0x30`; in simple mode a gap is normal, so this does not work there). Then, on the first SetReport `ok` after errors, request the mode again. A periodic cheap SetReport (info `0x02`, every 1–2 s) is enough to notice both ends; the cost is one `0x21` reply per probe. Without a probe a seize in simple mode is invisible and harmless (nothing to deliver), and a seize in full mode shows as a gap of the reports.

## Telekin (installed, pid 60373) running along

- Not quit, not touched. It read the same Joy-Con and never blocked or was blocked by anything beyond the above (its own SetReports during a seize would fail the same way; not checked at the moment of a seize).
- Its mode switching shows up in A's log: Telekin's system log has `simple mode requested` at `01:02:29` (on connect), `01:04:37` and `01:06:57` (its linger). At `01:04:37` A saw `0x30` stop, then `0x3F` at `01:04:39.78`, where Telekin logged "report mode is now 0x3F", "wake: full mode" and 45 ms later "now 0x30". What triggered the `0x3F` report there was not identified. One early run (a seize that was a no-op, see below) looked like a seize effect; it was this Telekin switch.
- Both readers set full mode on the same device without conflict; they only fight when one wants simple and the other full, as Telekin's linger and my reader did (the reader asked for `0x30` after every `0x3F`).

# Spec proposals

None.

# Questions

None.

# Worth checking

- An early device-level seize did nothing: B had opened the device through an opened `IOHIDManager` (non-seize) before `IOHIDDeviceOpen(seize)`; the second open is a no-op. The probe now leaves the manager unopened in device mode. The earlier non-effect is not a property of seize.
- Only a Joy-Con (L) over Bluetooth was tested; the (R) and USB were not.
- Whether a shared library should open with `kIOHIDOptionsTypeNone` and treat a seize by others as a pause (probe SetReport, resend mode) is a product decision; the data above says it is workable.
- Telekin's own behaviour during a seize (its SetReports failing, its `lastModeRequest` bookkeeping) was not tested.
- Probe processes: none left running (checked with `pgrep`). No key or mouse output, no global events, no windows.
