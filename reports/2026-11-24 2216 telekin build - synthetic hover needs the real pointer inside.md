---
type: report
description: The pointer probe measures row hover again with `--pointer-inside`; synthetic moves reach the rows only while the real pointer rests inside the probe window.
created: 2026-11-24T22:16:29+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The pointer probe measures row hover again, with the real pointer resting in its sidebar: `make probe-ui PROBE_ARGS="--visible --pointer-inside --driver=send,fake"`. Synthetic in-process moves reach the rows only while the real pointer is inside the probe window. No commit broke the event path.

Follow-up to `reports/2026-11-24 2212 telekin build - old probe reaches no row with the pointer parked.md`. That report's questions were answered as A and A: run the positive control, with Bo's pointer in the sidebar rather than on a row, and Bo confirmed the real cursor lay still inside the window during the earlier sighting.

The positive control ran once at 22:15:57, on `d3b3033`: no focus (accessory app, never key), a visible window at screen (920,28) to (1920,640), the abort guard off. Bo moved the pointer from the menu bar (978,1080) into the sidebar within the 5 s wait. It rested at (1056.6,322.0), window-local (137,294), left of every row (rows start at x 221). Before and after each driver it was unchanged, with no MOVED flag, and it was still there at the end.

| Driver | Moves | Row onHover | Tracking updates per move | Layout per move | Cursor sets | CPU per move |
|---|---|---|---|---|---|---|
| idle (control) | 45 | 0 | 0 | 0 | 0 | 0.15 ms |
| reach check | 1 | 2 | | | | |
| `window.sendEvent` | 45 | 62 | 6.20 | 0.69 | 0 | 13.46 ms (12.81 ms in the display cycle) |
| `window.sendEvent` + fake pointer | 45 | 12 | 1.20 | 0.13 | 0 | 3.74 ms |

Conclusions and their reasons:
- **Synthetic moves need the real pointer inside the window (measured, with a positive control).** This run and the 22:11 run of the 2212 report used the same build and setup. The only difference was where the real pointer rested: outside gave 0 for every driver and counter, inside gave REACHED. The idle sweep's 0 shows the resting pointer itself hovers no row, so the hovers follow the synthetic points. Bo watched both cases: the highlight swept with the pointer inside (the earlier sighting), and nothing happened with it outside (the 22:10 rerun).
- **What "broke" it:** `4fc06d3` and `9b3aaea` deliberately placed the window away from the real pointer and abort when the pointer enters it. That removed the precondition. Event construction, coordinates (ruled out in the 2212 report) and focus are not the cause. `main`'s later fixes (deadline, self-checks, test cleanup, DEBUG-only `.regular`) stay. `--pointer-inside` turns off only the placement rule and the abort guard, and only for that run.
- **The fake pointer does not replace the real one (measured):** with the pointer outside it reached nothing (2212 report). With the pointer inside it reached fewer rows than the plain driver (12 against 62 onHover calls). So the swizzled getters change something, but they are not the precondition.
- **No unattended guard for the hover cost:** the run needs Bo's pointer resting in the window. `make test` cannot do it.

The numbers are not yet a cost baseline, only a first reading. 13.5 ms per move and 6.2 tracking updates per move (mostly `_NSGraphicsView`, `SwiftUIAppKitButton`, `ContentViewHost`) are far above the 3.4 ms of the concept session's earlier run, and there are 0 cursor sets because the probe app is inactive. With the pointer inside, the view tree also has 6 tracking areas instead of 3.

Changes: `Sources/Telekin/UI/PointerProbe.swift` (`beb2820`, `d3b3033`): `--pointer-inside` (fixed window bottom right of the main screen, guard off, 5 s wait, then a sidebar check that refuses the sweep when it fails, the real pointer logged before and after each driver with a MOVED flag, fixed sweeps skipped to fit the 15 s cap). `CLAUDE.md` "UI performance" no longer says in-process events cannot reproduce hover, and it names the measuring run. `make test` (485) and `make check` green. The run's log is `build/probe-ui.log` until the next run overwrites it; the table above holds its numbers.

# Spec proposals

None.

# Questions

## Should the hover cost get an unattended guard?
From: this run's task. The probe now measures only while Bo rests the pointer in its window. An unattended variant would have to place the window under the real pointer, wherever it is. The window would then open under Bo's cursor and could catch a click.
- [ ] A: No; the probe stays a run Bo starts with the pointer in the sidebar, after changes to the rows or the hover code.
- [ ] B: Yes; prepare a variant that opens the window with its sidebar under the current pointer (clicks ignored, as short as possible) and judge it from a test run.

## Keep the fake-pointer driver?
From: this run. It is not the precondition, and with the pointer inside it changes the counts (12 against 62 onHover calls), so it does not measure the real case.
- [ ] A: Remove it and the `FakePointer` swizzle; keep `send` as the measuring driver.
- [ ] B: Keep it as a diagnostic.

# Worth checking

- The 62 onHover calls for 45 moves over 7 rows are more than one enter and one exit per row (about 14). Hover may flicker on each move, which would fit the high tracking-update count. Not examined.
- The first reading (13.5 ms per move) is from one run without focus. Compare it with a live profile of the real app before using it as a baseline.
