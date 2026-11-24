---
type: report
description: "The profiled probe run now fits in under a minute with a hard cap, and the probe no longer posts CG events that moved the real cursor; written, not run."
created: 2026-11-24T21:31:50+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Prepared, not run. `make test` and `make check` green. Follow-up to `reports/2026-11-24 2127 telekin build - probe can profile itself and name rebuilding views.md`.

1. Why the sweep "never started" (inferred from the code and timings, not observed): the go-file handshake probably worked. The probe prints its results only after all drivers have finished, and the profile run asked for 10 sweeps for every driver: 70 moves x 40 ms x 10 = 28 s per driver, about 112 s for idle, two event drivers and the CG driver. The script waited 60 s for the RESULT line, xctrace stopped at 25 s, and the probe was killed with all its output still unprinted. That fits the 79 s run (10 + 4 + 60 + xctrace wrap-up). I did not confirm that the probe saw `build/probe-go`; if the next run still shows nothing, the `waiting for` line plus a missing sweep means it did not.
2. Fixes: the idle control always runs one sweep; `--driver=send` or `--driver=post` runs one driver; `make probe-ui PROFILE=1` uses `--sweeps=5 --driver=send` (idle 2.8 s + 14 s, about 17 s of probe time). `tools/probe-profile.sh` has a budget: 10 s to reach the go file, 4 s head start, 30 s for the RESULT, SIGINT to xctrace (it saves the trace on SIGINT) with 10 s to finish, a watchdog that kills xctrace and the probe at 55 s, and the exit trap as before. Worst case about 54 s. xctrace's own limit is 40 s.
3. The CG driver is removed: Bo saw the real cursor move and a hover show. `CGEventPostToPid` is the only driver that goes through the window server, and it reached no row in the last run. `window.sendEvent` and `NSApp.postEvent` stay in-process and cannot move the real cursor (inferred: they never leave the app's event queue). Plain `make probe-ui` now takes about 2.8 s x 3 = 9 s of sweeps.

Run later, on Bo's word: `make probe-ui PROFILE=1` (trace in `build/probe-ui.trace`, log lines as before).

# Spec proposals

None.

# Questions

None.

# Worth checking

- If the next profile run still ends without a sweep, make the probe print a line when it leaves the wait (`go file seen`); I left that out to keep the output unchanged.
- The probe's results come only at the end of the whole run: a killed run loses them. Printing per driver would avoid that; not done (smallest change).
- 5 sweeps of one driver give about 350 moves, roughly 1.2 s of main-thread CPU, so the trace holds on the order of a thousand samples.
