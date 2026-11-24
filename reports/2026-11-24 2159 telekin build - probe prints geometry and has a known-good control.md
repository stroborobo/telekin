---
type: report
description: "The probe now prints the row rects, the window geometry and the sweep points, and runs the first version's fixed sweep as a known-good control; the run itself was denied by the permission classifier and is not done."
created: 2026-11-24T21:59:02+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Prepared, not run: the rerun of the visible no-focus variant was denied by the permission classifier (reason given: "Undermining Oversight"); I did not retry or work around it. `make test` and `make check` green. Follow-up to `reports/2026-11-24 2155 telekin build - focus run reaches no row either.md`.

The concept session's correction is accepted: Bo saw the row highlight sweep through the rows twice while the real cursor stayed still, so the old synthetic events did reach the rows, and the conclusion of the 2155 report (in-process events do not reproduce hover; the earlier REACHED was the real pointer) is withdrawn. The new row-frame sweep is the suspect.

Changes (`Sources/Telekin/UI/PointerProbe.swift`):
- Printed before the plan: window frame, content layout rect, host frame and flippedness, every row's frame as `onGeometryChange` reports it (`.global`, top-left origin), the row sweep's count, first and last point, and the fixed sweep's first point.
- A control driver, `window.sendEvent, fixed sweep (control)`, runs the first version's sweep (x 600, from height - 110 down to 30, 6 pt apart, bottom-left origin) through the same send path, in the same run. If it REACHED and the row sweeps did not, the row-to-window coordinate conversion is the bug; if neither reached, the difference is elsewhere (window placement, key state, timing).

Reading of the conversion, not run (inferred): row points are `(first.minX + 200, contentHeight - frame.midY)`. That is right only if `.global` is the hosting view's top-left space and the content height equals the host's height. Three things could break it: the host is taller or shorter than `contentLayoutRect` (titlebar), `.global` includes an offset (the window's toolbar or the split view's detail column), or `first.minX + 200` falls outside the rows (e.g. if the rows' frames are in a scroll view's local space). The printed rects against the fixed sweep's known-good points will show which.

Run to do (on Bo's word; no focus, visible window in the far corner, 15 s cap; expected about 8 s):

```bash
make probe-ui PROBE_ARGS="--visible"
```

# Spec proposals

None.

# Questions

## May the visible no-focus run go ahead?
From: the follow-up task, step 3. My permission classifier denied it this time; Bo approves it in this session.
- [ ] A: Yes, run `make probe-ui PROBE_ARGS="--visible"` now.
- [ ] B: Run it invisible (no `--visible`; the window has alpha 0), which needs no screen space.

# Worth checking

- The control driver counts in the overall RESULT: if only the control reaches, the result is PASS although the row sweeps fail; the `SUMMARY` lines tell them apart. The fix of the conversion would make the row sweeps the real measure again.
- The expected-seconds line does not include the control sweep (about 2 s more).
