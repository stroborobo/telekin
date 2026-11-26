---
type: report
description: A profiled hover run with a key window shows where hover time goes on this Mac; about 40 % is macOS redrawing the enlarged, recoloured pointer each time a row's hover changes, and the tracking-area count is not the cost.
created: 2026-11-26T12:22:51+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The profiled HID run with focus passed. Hover is still clean: one enter and one exit per row and sweep. With a key window, as in Bo's live case, the ~9 tracking-area updates per move of the no-focus run drop to 1.2. Most of the hover cost is somewhere else: macOS sets the pointer again at every row hover change, and on this Mac each set redraws a custom pointer image (about 6 ms per set).

Follow-up to `reports/2026-11-26 1158 telekin build - real hid hover is clean, no flicker.md`. Its question was answered A: a profiled HID run, this time with focus. Bo's mandate, relayed by the concept session, is to keep diagnosing until it's clear what to change, and to build no fix before the cause-and-options report.

Getting the run to work took three probe fixes, each found by a failed go that moved nothing:
- **`82362ff`:** the `PROFILE` line's `--driver=send` no longer overrides `--driver=hid`. The cap is 45 s with a profile, so the profiler's 4 s head start fits. `probe-profile.sh` waits for its exact ready line, because `--min-idle` prints a "waiting for" line of its own. A bug that was already there: `FOCUS=1` with `PROBE_ARGS=…` on the command line dropped `--focus`; it is now `override`.
- **`fa781f9`:** the 12:11 go stopped at `no screen corner is 40 pt or more away from the real pointer`. With the pointer mid-screen, the 1000 pt window fits no corner. HID runs now take the farthest corner without the gap: real input aborts them anyway, and a pointer resting on a row fails the idle control.
- **`20aede2`:** the 12:15 go stopped at `--focus: app not active or window not key`. `probe-profile.sh` always launched with `open -g`, and an app started that way never becomes active (report 2155 had recorded this already). It now takes `PROBE_OPEN` from the Makefile.
- **`628fa1c`:** found while walking the path before the next go. The plan check still used 12 s with a profile. The HID run itself would have passed (10.8 s).
- **`efea663`, Bo's request:** `make probe-ui NOBUILD=1 …` starts the bundle prebuilt with `make probe-app`. It refuses if the bundle is missing or was built with another `FOCUS` setting. Before "run ready", the bundle is built and its grant checked, so that after "Start" the first thing Bo sees is the idle wait.
- **Checked before the go, without focus or cursor moves:** `make -n` of the exact command. A profiled `--driver=send --min-idle=1` run with an invisible window (idle wait, ready line, xctrace attach, go file, 340 moves, trace saved, 24 s). The grant on the exact bundle, CDHash `5067d47cd9864827c1d4b7116eececc3c2cc34b4`: `may post events true`.

The run: 12:20, `make probe-ui NOBUILD=1 PROFILE=1 FOCUS=1 PROBE_ARGS="--driver=hid --min-idle=5"`. Idle was 18 s, the display awake, the screen not locked. The window was key, the app active, regular activation policy, 6 tracking areas (3 without focus). Result: `RESULT PASS`. The real pointer rested inside the window at (951.9,559.0), above the rows. The idle control still saw 0 hovers and 1 cursor set. The reach check reached the rows, as in the 2216 report.

| Run | Moves | Row onHover | Tracking updates per move | Layout per move | Cursor sets per move | CPU per move (idle) |
|---|---|---|---|---|---|---|
| 1158, no focus | 45 | 12 (6 / 6) | 9.27 | 0.13 | 0 | 5.62 ms (2.94 ms) |
| this run, focus, profiled | 225 (5 sweeps) | 59 (29 / 30) | 1.18 | 0.13 | 0.17 | 4.78 ms (2.43 ms) |

With focus, tracking updates per move by class: `_NSGraphicsView` 0.65, `SwiftUIAppKitButton` 0.26, `ContentViewHost` 0.26; none added or removed. Every move's hit test found `PlatformGroupContainer`. Each sweep logged the same 8 hover changes (`-45F4 +282E`, `-282E +4114`, … `-8315`), with no row entering and leaving on consecutive moves.

Trace (`build/probe-ui.trace`, Time Profiler, 1 ms samples, main thread). There are 932 samples during the sweeps and display cycles. 349 of them are the probe's own per-move hit-test log, the `closure #3` in `measure`: probe overhead, which sits in the idle control too. The remaining 583 ms over 225 moves (2.6 ms per move) split as:

| Where | Samples (ms) | Share |
|---|---|---|
| `-[NSCursor set]`, called from `_NSTrackingAreaAKManager setCursorForMouseLocation:` ← `NSHostingView.cursorUpdate` ← `NSSplitView cursorUpdate:` | 231 | 40 % |
| … of it inside `_AXFMouseCursorGenerator createImageForScale:` (`createImageWithSizeRenderInstructions`, `_pdfPage`) | 228 | 39 % |
| Layout (`_layoutViewTree`, the `_NSGraphicsView` passes; frames below `_NSViewLayout` are unsymbolicated) | 159 | 27 % |
| SwiftUI graph update (`AG::Subgraph::update`) | 69 | 12 % |
| Tracking areas without the cursor set (`updateTrackingAreasWithInvalidCursorRects:`) | 19 | 3 % |
| HID post + check, hit tests outside the log, printing | ~70 | 12 % |

(The shares overlap: the cursor set runs inside the tracking-area update, and everything runs inside the CA commit.)

Conclusions and their reasons:
- **The tracking-area update count is not the cost (measured).** With focus it is 1.2 per move, and the tracking-area update proper takes 19 ms of 583. The 9.27 of the no-focus run came with an inactive app and does not describe Bo's live case.
- **About 40 % of the hover cost is the pointer being redrawn (measured).** Almost all of `-[NSCursor set]` is `_AXFMouseCursorGenerator` rendering a pointer image: 231 ms for 39 sets, about 6 ms per set. This Mac has a customized pointer: `com.apple.universalaccess` has `cursorIsCustomized = 1`, `mouseDriverCursorSize ≈ 2.01`, and its own fill and outline colours (read, not changed). That `_AXFMouseCursorGenerator` exists because of this setting is inferred from its name and the setting, not tested against a default pointer.
- **The pointer is set at row hover changes (inferred from counts).** 39 sets in 5 sweeps of 8 hover changes is about one set per change. The stack: the hosting view's `cursorUpdate` → `NSSplitView cursorUpdate:` → the tracking-area manager sets the cursor for the location. Telekin's rows set no cursor themselves (the probe counts `NSCursor set`; the rows have no `pointerStyle`).
- **Layout is the second item (measured):** 29 layout passes (`_NSGraphicsView`, 0.13 per move) cost 159 ms, about 5.5 ms each. What it lays out is unsymbolicated in the trace.

What this means for Bo's live case (inferred): every row the pointer crosses costs about 6 ms for the pointer redraw plus, at times, a layout pass of about 5 ms. Users with the default pointer would likely pay much less for the first item.

# Spec proposals

None.

# Questions

## Next diagnostic step?
From: this run. Two parts of the cause are not pinned down yet: which cursor is set at each change (the same arrow every time would make the set redundant), and what the `_NSGraphicsView` layout passes lay out. Both can be logged per move, with the probe's own hit-test log made optional, since it costs ~1.5 ms per move.
- [ ] A: Prepare a focus HID run that logs, per move, cursor sets (which `NSCursor`, from which view's `cursorUpdate`) and each layout pass with its duration and the view's SwiftUI host. No profiler, prebuilt, ~25 s, Bo hands off.
- [ ] B: The diagnosis is enough. Write the cause-and-fix-options report now from what is known.

## Compare against the default pointer?
From: this run. The custom-pointer finding has no positive control. A rerun with the default pointer size and colours would show how much of the 6 ms per set is the customization. That changes Bo's Accessibility settings, which only Bo can do, and they would set them back after the ~25 s run.
- [ ] A: Yes, Bo switches the pointer to default for one run.
- [ ] B: No; keep the custom pointer as the case that matters (it is Bo's live setup).

# Worth checking

- The focus run had the real pointer inside the window at the start (6 tracking areas against 3), while the 1158 run had it outside. So the focus and no-focus numbers differ in two things, not one.
- `CPU per move` includes the probe's per-move hit-test log in the drivers and the idle control alike. Subtract the idle figure, as the table does, before comparing it with the live app.
- The probe fixes `82362ff` to `628fa1c` came from failed gos. Each failure stopped before any move, and they are listed above.
