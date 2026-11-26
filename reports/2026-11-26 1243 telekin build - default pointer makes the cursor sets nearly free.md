---
type: report
description: With the default pointer, the same hover runs spend no measurable time setting the cursor, so the redundant cursor sets cost time only with a customized pointer, about 1 ms per move here.
created: 2026-11-26T12:43:06+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The control with the default pointer confirms the cause. The same 17 and 41 redundant arrow sets still happen. But `-[NSCursor set]` no longer shows up in the profile at all (0 samples, against 231 with Bo's custom pointer), and `_AXFMouseCursorGenerator` is gone from the trace. So the cursor-set cost exists only with a customized pointer. Here it was about 1 ms of the 2.6 ms per move.

Follow-up to `reports/2026-11-26 1228 telekin build - every hover change re-sets the same arrow cursor.md`. Its question "Compare against the default pointer?" was answered A by Bo, relayed by the concept session, with a go to test right away. The concept session set the pointer to default and keeps the backup to restore it (`mouseDriverCursorSize` 1, black fill, white outline, `cursorIsCustomized` false). I did not touch those settings.

Both runs were on the prebuilt focus bundle from 1228, with no rebuild (CDHash `ebf7aa19302962dc4b0e92eba692a7b000b8e0d4`, code `f5e69f8`). Both were `RESULT PASS`, with the window key and the app active, and the real pointer outside the window at (872,573) at the start.

| Run | Pointer | Moves | Row onHover | Cursor sets | CPU per move (idle) |
|---|---|---|---|---|---|
| 1228 setup (`--no-hit-log --sweeps=2`) | custom (1228) | 90 | 24 | 17 | 3.97 ms (0.72 ms) |
| same, 12:41 | default | 90 | 24 | 17 | 3.64 ms (0.77 ms) |
| 1222 setup (profiled, hit log on, 5 sweeps) | custom (1222) | 225 | 59 | 39 | 4.78 ms (2.43 ms) |
| same, 12:42 | default | 225 | 60 | 41 | 4.20 ms (1.87 ms) |

The trace, in main-thread samples of 1 ms during the sweeps, without the probe's own hit-test log:

| Where | Custom pointer (1222) | Default pointer (12:42) |
|---|---|---|
| All work besides the probe's log | 583 | 356 |
| `-[NSCursor set]` | 231 | 0 |
| `_AXFMouseCursorGenerator` (pointer image render) | 228 | 0 (absent from the whole trace) |
| `setCursorForMouseLocation:` (incl. the set) | 262 | 30 |
| Tracking-area update | 281 | 48 |
| Layout (`_layoutViewTree`) | 159 | 134 |
| SwiftUI graph update | 69 | 56 |

Conclusions and their reasons:
- **The default pointer was applied (measured).** `_AXFMouseCursorGenerator` and `_AXFCursorSetAndReturnSeed` appear nowhere in the new trace. In 1222 they were under every cursor set.
- **The cursor sets happen either way (measured).** Per hover change there is exactly one set, every one `arrow (already current)` via the same `cursorUpdate:` chain up to the root hosting view: 16 + 1 in run 1, as in 1228. Hover stays clean, one enter and one exit per row and sweep.
- **With a custom pointer each set costs about 6 ms; with the default, no measurable time (measured):** 231 samples against 0 for about 40 sets. Per move that is about 1.0 ms of 2.6 ms (583 → 356 samples over 225 moves).
- **Thread-CPU numbers move less (measured, noisy):** 0.3 to 0.6 ms lower per move. But the idle control alone varies by 0.5 ms between runs, so these numbers cannot separate effects this size. The profile can.
- **What is left with the default pointer:** about 1.6 ms per move, mostly layout (134) and the CA commit around it, then the SwiftUI graph update (56). That is the ordinary cost of a SwiftUI hover update. No single redundant step stands out.

For the fix question of the 1228 report, this means: option A (skip the redundant arrow set at the root) removes about 1 ms per move for users with a customized pointer, Bo included, and nothing measurable for everyone else. It does not touch the remaining 1.6 ms.

# Spec proposals

None.

# Questions

## Which fix to build? (repeated from 1228, now with the control)
From: 1228 and this run. A removes the custom-pointer cost (about 1 ms per move here, about 40 % of hover time) at its last step. B is unmeasured. C leaves it, since only customized pointers pay.
- [ ] A: Build option A test-first, then measure it with the 1228 run on Bo's custom pointer (cursor sets should drop to 0, profile `-[NSCursor set]` to 0).
- [ ] B: First a probe variant of `onContinuousHover`, measured against 1228.
- [ ] C: Leave it.

# Worth checking

- Both control runs ran while Bo was away, after the concept session had written the default pointer settings. That they took effect is shown only by the trace (no `_AXF…` frames), not by a screen check.
- The 1222/12:42 pair differ in starting state, as in 1222/1228: here the pointer was outside the window, there inside. The samples per cursor set (about 6 ms against 0) do not depend on that.
- Bo's pointer settings are the concept session's to restore. I told it right after both runs ended.
