---
type: report
description: The pointer probe now measures row hover through the window server, like real mouse moves; each row enters and exits exactly once, so the suspected hover flicker does not exist on the real path.
created: 2026-11-26T11:58:50+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The first HID run measured: with moves posted through the window server, as real mouse moves arrive, every row the sweep crossed entered once and exited once. No row flickered. The flicker lead from the in-process run (62 onHover calls for 45 moves) does not show on the real path. So the `HoverReveal` fix proposed in the 2229 report is not needed and stays unbuilt.

Follow-up to `reports/2026-11-25 0349 telekin build - hid run aborted by its own cursor check.md`. Its answers were A for fixing the check and B for only logging the display state.

What happened in between:
- **Check fix, `8803213`:** the probe now checks the cursor after the pause, and gives its own posted move up to 100 ms to arrive. A move that never arrives ends as `probe failure: … did not arrive`, no longer as real input. A key, click, scroll or a cursor somewhere else still aborts at once, exactly as before. The hid start also logs `main display asleep`. Tests are in `HIDDriverInterruption`.
- **Rebuild:** new CDHash `301f5334ff84181a73c45ea0ebd236777949ea3d`, `may post events true`. So the grant survives a code change (measured).
- **Night waiting run:** started 25 Nov at 10:03 on that bundle. It ended at 12:51 with `HIToolbox: received notification of WindowServer event port death`, when the Mac crashed. It was still waiting and had posted nothing, so it measured nothing. It was not restarted: it was the Mac, not a probe bug.
- **`--min-idle=N`, `145ad94`:** for a hands-off run Bo starts by hand. The probe waits up to 30 s, with no window, until N s pass without input, then runs once. Whole seconds from 1 to 3600 are accepted; anything else is refused before any window opens (checked with `--min-idle=0`). Tests are in `HIDDriverRequiredIdle`. `make test` gives 485 + 15, and `make check` is green.
- **Rebuild:** CDHash `84418158f120b88103d2939608841b647037fb2d`, `may post events true`. That is the second code change the grant survived.

The measuring run, 26 Nov at 11:58: `probe-norebuild.sh --driver=hid --min-idle=5`. This is the `open -g -W -n …` call of `make probe-ui`, without a rebuild. Bo announced it and kept their hands off. Idle was 17 s at the start, the display awake, the screen not locked, no focus (not key, not active, accessory app). The window was visible at screen (920,28) to (1920,640). Result: `RESULT PASS`.

| Driver | Moves | Row onHover | Enters / exits | Tracking updates per move | Layout per move | Cursor sets | CPU per move |
|---|---|---|---|---|---|---|---|
| idle (control) | 45 | 0 | 0 / 0 | 0 | 0 | 0 | 2.94 ms |
| reach check (`window.sendEvent`, real pointer outside) | 1 | 0 | | | | | |
| `CGEvent.post(cghidEventTap)` | 45 | 12 | 6 / 6 | 9.27 | 0.13 | 0 | 5.62 ms (5.42 ms in the display cycle, 0.19 ms in the post) |

Conclusions and their reasons:
- **The HID path reaches the rows (measured, positive control in the same run).** The idle control's 0 and the moved real cursor show the hovers follow the posted points. The real pointer was logged at (854,714) before the driver and at (1341,189) after it, which is the last posted point (window (421,161) + origin (920,28)).
- **No flicker on the real path (measured).** The per-move log shows each row's enter and exit once, in order: `+72C2`, `-72C2 +70F3`, `-70F3 +9BE8`, `-9BE8 +2930`, `-2930`, (gap between the sections) `+DD9E`, `-DD9E +7A14`, `-7A14`. No row entered and left on consecutive moves without leaving its frame. The hit test found `PlatformGroupContainer` on all 45 moves; no AppKit control ever came up under the pointer. So candidate 1 of the 2229 report (the `allowsHitTesting` feedback loop) is refuted for this path, and candidates 2 and 3 have no flicker left to explain.
- **The 62 onHover calls of the 2216 run were an artifact of the in-process driver** with the real pointer resting inside the window (inferred: same rows and sweep, only the driver differs). In-process numbers should not be used for hover costs any more; the HID driver is the measuring driver.
- **Where the cost is (measured, one run):** 2.7 ms per move above idle, almost all in the display cycle after the move. There are 9.27 tracking-area updates per move, led by `_NSGraphicsView` (3.64), `CGDrawingView` (0.78), `KeyViewProxy` (0.76) and `SwiftUIAppKitButton` (0.64), with 0 row bodies and 0.13 layouts per move. So the rows are not re-rendered on hover. AppKit re-registers tracking areas on every move instead. The cause of that is not yet examined. Cursor sets are 0 because the probe app is inactive, so cursor cost is not measured.

Not done:
- The cursor restore at the end is in the code path (`RESULT PASS` calls `HIDDriver.restore()`), but no line in the log confirms it.
- One run only, without focus. The numbers are a first HID reading, not a baseline.

# Spec proposals

None.

# Questions

## Next target: the tracking-area updates?
From: this run. Hover is clean, but every move costs ~9 tracking-area updates, mostly in `_NSGraphicsView`, and 2.7 ms in the display cycle. A Time Profiler trace of a HID sweep (`PROFILE=1` with `--driver=hid --min-idle=5`) would show who triggers them.
- [ ] A: Yes: prepare a profiled HID run (Bo hands off ~20 s, on go).
- [ ] B: No: hover costs are fine as they are; stop the probe work here.

# Worth checking

- **The top row was never hovered, and hover changes came about one row later than the reported frames predict.** The first posted point (421,425), which is top-left y 135, lies in row E7E4's reported frame (117–153), but the first enter went to 72C2 (154–190). The last point is (1341,189) on screen, which is exactly where the cursor ended, so the posting is right. The offset of about 37 pt is between the rows' `.global` frames and where tracking fires. Unexplained, and it does not change the flicker result.
- **The start script lives in the session scratchpad** (`probe-norebuild.sh`, recreated after the crash cleared it), not in the repo. It makes the same `open` call as `make probe-ui`, minus the rebuild, so a granted CDHash stays the same.
- **`--min-idle` alone reuses the `--wait-idle` wait** with a 30 s limit and faster polling, and its log lines still say `--wait-idle`. This is cosmetic.
