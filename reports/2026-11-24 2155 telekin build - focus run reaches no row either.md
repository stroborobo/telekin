---
type: report
description: "The focus setup (active app, key window, real pointer outside, all self-checks ok) also reaches no row: in-process mouse events do not reproduce hover, so the earlier 3.4 ms per move was most likely the real pointer."
created: 2026-11-24T21:55:26+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

NO EFFECT, so step 5 did not start. Follow-up to `reports/2026-11-24 2151 telekin build - visible no-focus window reaches no row.md`. `make test` and `make check` green.

`--focus` was added (opt-in; `make probe-ui FOCUS=1`): regular activation policy (DEBUG code in `main.swift`, only with `--pointer-probe --focus`), started with `open` in the foreground, `LSUIElement` off in the probe's plist, window made key with a 3 s activation wait. Two attempts: the first, with the background start (`open -g`) and `LSUIElement` on, never became active (`SETUP INVALID: --focus: app not active or window not key`, no sweep, nothing taken); the second, started in the foreground like the earlier PASS run, did: window key true, app active true, policy 0.

Second run, all self-checks passed: tracking areas present (3), counters positive control ok, 7 rows from their frames, idle sweep 0 hovers, real pointer outside the window (Bo had moved it to the menu bar; the probe checks at start and on every pause). Results: reach check at the first row's centre 0 onHover calls; `window.sendEvent` 45 moves, 0 onHover calls, all counts 0; `NSApp.postEvent` 45 moves, 0 onHover calls, all counts 0; RESULT FAIL. Total run about 10 s, under the 15 s cap.

Conclusion (inferred from five no-effect runs in four setups: invisible, visible, and key-and-active, each with the pointer outside): synthetic `NSEvent`s delivered in-process do not reach SwiftUI's row hover. The only run that showed REACHED (104518f) had the old fixed x = 600 sweep with Bo's real pointer lying over the window, so its ~3.4 ms per move and ~0.77 tracking updates per move were most likely caused by the real pointer, not by the probe's events. The per-move cost is therefore measured only by the concept session's live profile of the real app, not by this probe.

# Spec proposals

None.

# Questions

## Keep the probe?
From: the follow-up task, step 5 (shrink the probe to what is needed). The probe cannot drive hover; what it still does is the counters, the self-checks and the profiling wrapper.
- [ ] A: Keep it as a counter and profiling harness for a real pointer (Bo moves the pointer over the window while `PROFILE=1` records; the counters then count real moves). Small change: a `--wait-for-pointer` mode that replaces the drivers by a timed window.
- [ ] B: Delete the probe, its Makefile target, the script and the swizzle counters; keep only the hover-variant switches and the hover test (row bodies).

# Worth checking

- A third in-process route (calling `mouseMoved:`/`mouseEntered:` on SwiftUI's tracking owner) would skip AppKit's tracking logic, which is the part under suspicion, so it would not settle the question; not built.
- Leaving the probe as is costs maintenance and shows a window; option B in the question removes it. I recommend A only if Bo will keep profiling by hand, otherwise B.
