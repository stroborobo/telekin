---
type: report
description: "While a game runs, switching the stick mode or a stray simple report no longer drops a Joy-Con out of full mode."
created: 2026-11-15T17:58:10+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 9dea672f1b9bc10d24470f599ef7d1350a5022cd
agent: claude/claude-sonnet-5-5
---

# Result

Fix run for the review findings on the 1.1.2 game hold (version stays 1.1.2; the build number is the commit count). Follows `2026-11-15 1754 telekin build - stick mode switch repeats lost request.md`.

1. `stickModeChanged(to: .simple)` during a game now requests full, not simple; the 8-direction stick stays (`.analogAsHat`).
2. A simple report in simple stick mode during a game requests full (once per second at most) and still returns the hat; `tick` repeats a lost request until a full report arrives (new state `heldFull`). Precise already asked on a simple report.
3. `GameWatcher.anyGameRunning` ignores `isTerminated` apps.

223 tests green (5 new). Tests for 1 and 2 (three tests) failed against the old code and pass now; the two precise `awaitingFull` tests (game starts or quits while awaiting) passed already and stay as guards. `make app` builds. Not tried on a Joy-Con or with a real game.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Not done: a Joy-Con that never answers still gets a request every 10 s (plus the Home-LED write). Fixing it needs a give-up rule the spec doesn't have; left alone.
- Whether `didTerminate` really fires while the app is still listed was not measured; the guard is harmless either way.
