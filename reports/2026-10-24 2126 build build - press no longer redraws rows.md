---
type: report
description: "Lazy rows are back on main, and a controller press with Settings open no longer re-evaluates every row (about 20 ms down to about 12 ms per change)."
created: 2026-10-24T21:26:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

Lazy rows are restored on main and a controller press no longer makes every built row re-evaluate. Follow-up to `reports/2026-10-24 2121 build build - slider is the fixed cost.md`.

- **Lazy rows back:** `git revert 9d41d2a` (nested `LazyVStack`, `scrollTo` via the layer); 172 tests green. Ready to install.
- **1 row against 0 rows** (already in the 2121 report): 0 rows 153–164 ms, 1 row 328–341 ms; the jump is the `Slider` of `ControllerSettings`, not the rows.
- **Press cost, measured:** probe `press` (HID off, 40 alternating press/release of one input through `store.send`, every 50 ms, same path as the HID callback). Before: 18 row bodies per change at 12 rows, 36 at 100 rows (all built rows, lazy), 18–21 ms per change. Cause: every row observed the whole `Store` and got a `KnownDeviceType` with live `held`/`taps`; `LayerList` also re-evaluated twice per change.
- **Fix (`perf(window): a controller press no longer re-evaluates every row`):** rows hold `store` unobserved and get `follow` as a value; `DeviceDetail` passes the known type without `held`/`taps` (`withoutLiveInput`) to the list, so unchanged rows compare equal. After: 0 row bodies per change, 11–13 ms per change (the rest is the page above the rows). Nothing in the Settings window displays held inputs (only the reducer reads them), so no live display is lost; the follow scroll still works (probe `follow`, s12).
- **Carry-over across controllers:** already fixed in `199c113` with a reset in `onChange(of: known.deviceType)`; `.id(type)` measured +75 ms per switch (115 → 187 ms at 12 rows), so it was not used.
- Counting row bodies was done as part of the press probe (`probe/press-probe.swift.txt`).

# Spec proposals

None.

# Questions

None.

# Worth checking

- The row highlight after "+" (`follow` now arrives as a value): the scroll still works in the probe, the 1 s highlight was not looked at.
- The remaining ~12 ms per press are the page's own evaluation; not pursued, it is below a frame.
