---
type: report
description: A real default-pointer control and a repeat with the custom pointer still on screen both show no time in cursor sets; the 1243 report wrongly called the repeat a control, and the cause of the earlier 6 ms per set is narrowed but not settled.
created: 2026-11-26T12:44:57+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

**Correction to 1243:** the 12:42 runs were not a default-pointer control. Bo's pointer stayed large and magenta on screen. Only the preference file said default, because the concept session's `defaults write` was not applied by the system. 1243's line "The default pointer was applied (measured)" is wrong. The trace showed only that the app did not run `_AXFMouseCursorGenerator`.

The real control (12:44): Bo set the pointer size slider to minimum and reset the colours in System Settings. It shows the same as the repeat: about 40 cursor sets, all redundant arrows, and almost no time in them (1 sample against 231 in 1222). So whatever made each set cost about 6 ms in 1222 was absent at 12:42 and at 12:44 alike.

Follow-up to `reports/2026-11-26 1243 telekin build - default pointer makes the cursor sets nearly free.md`. Bo set the pointer size and colours back to default for the control and was away for the run, relayed by the concept session.

All runs used the prebuilt focus bundle (CDHash `ebf7aa19302962dc4b0e92eba692a7b000b8e0d4`, code `f5e69f8`), no rebuild, all `RESULT PASS`, window key, app active.

| Run | Pointer on screen | Prefs the app could read | Moves | Cursor sets | `-[NSCursor set]` samples | `_AXF…` in trace | CPU per move (idle) |
|---|---|---|---|---|---|---|---|
| 1222, profiled | custom | custom | 225 | 39 | 231 | yes (228) | 4.78 ms (2.43) |
| 1228, logged | custom | custom | 90 | 17 | (not profiled) | (not profiled) | 3.97 ms (0.72) |
| 12:41 repeat, logged | custom | default (unapplied write) | 90 | 17 | (not profiled) | (not profiled) | 3.64 ms (0.77) |
| 12:42 repeat, profiled | custom | default (unapplied write) | 225 | 41 | 0 | no | 4.20 ms (1.87) |
| 12:44 control, logged | default | default | 90 | 17 | (not profiled) | (not profiled) | 3.43 ms (0.42) |
| 12:44 control, profiled | default | default | 225 | 41 | 1 | no | 4.44 ms (1.53) |

Main-thread samples besides the probe's own log: 583 (1222), 356 (12:42), 426 (12:44). In every logged run, every cursor set was `arrow (already current)`, one per hover change. Hover was clean in all of them.

What this shows (measured unless marked):
- **The redundant arrow sets happen with any pointer:** 17 and 41 sets in every run, the same chain up to the root hosting view.
- **The expensive path (`_AXFMouseCursorGenerator`, about 6 ms per set) ran in 1222 only.** It did not run at 12:42, with the custom pointer still on screen, nor at 12:44 with the default pointer.
- **Two explanations fit, and these runs cannot separate them:**
  1. The app decides from the preferences it reads (`cursorIsCustomized` and others in `com.apple.universalaccess`) whether to render the pointer image itself. At 12:42 the file already said default, so the app skipped it although the screen still showed the custom pointer (inferred).
  2. The generator caches its image, and in 1222 it was rendering for the first time in that probe process. Every probe run is a new process, so this is less likely, but it is not excluded (inferred).
- **What the fix question now depends on:** under explanation 1, Bo's real setup (custom pointer, prefs saying so) pays about 1 ms per move, as in 1222. Option A of 1228 (skip the redundant arrow set) would remove that. Under explanation 2, the cost was a one-off, and A gains little.

The separating run: one profiled run like 1222 again, after Bo restores the custom pointer. If `_AXFMouseCursorGenerator` and about 6 ms per set come back, explanation 1 holds. If not, the 1222 cost is not reproducible.

No new code in this run.

# Spec proposals

None.

# Questions

## Repeat the 1222 profiled run with the custom pointer restored?
From: this run. It decides whether the 6 ms per set is real for Bo's setup. It is the same prebuilt command as 1222/12:44, about 30 s, with focus, and Bo hands off.
- [ ] A: Yes, once Bo has restored the pointer (size and colours as before).
- [ ] B: No; decide the fix question without it.

# Worth checking

- The 1243 report stays as sent (reports are final). This report supersedes its conclusion about the 12:42 runs.
- "Prefs the app could read" for 12:42 comes from the concept session's account of its `defaults write` and from my read at 12:43 (`cursorIsCustomized` 0, `mouseDriverCursorSize` 1). That read came after Bo's slider change had also begun, so it does not prove what the file held at 12:42 alone.
- CPU per move stays too noisy to separate effects of about 1 ms (the idle control varies from 0.4 to 2.4 ms between runs). The profile samples are the measure here.
