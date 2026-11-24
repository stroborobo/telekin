---
type: report
description: "The pointer probe now runs without focus, caps itself at 15 s and checks itself; with an invisible window neither event driver reaches a row, so the earlier REACHED may have been the real pointer."
created: 2026-11-24T21:50:04+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Steps 1 to 4 done as far as possible; step 5 (isolating the per-move cost) is blocked. Follow-up to `reports/2026-11-24 2146 telekin build - no-focus probe step 1 stopped at a permission.md`. `make test` (7 + 485) and `make check` green. I ran the probe six times in total, all without focus: accessory app, started with `open -g`, invisible window.

Step 1 (no-focus experiment), variant A (invisible window, mouse events on, placed in the corner farthest from the real pointer, pointer checked before and during): both drivers NO EFFECT, 0 onHover calls out of 45 moves each, also a one-move reach check at the first row's centre: 0. Variant B (visible window) was denied by the permission classifier again; not retried, not worked around. Bo approves it in the concept session or here.

What this means (inferred, not proven): with these settings in-process mouse events do not reach SwiftUI's row hover. Candidates for the difference to the earlier PASS run (key and active window): the window being invisible or not key/active, or the earlier REACHED having been the real pointer lying over the deadzone row (Bo's note). Variant B separates the first from the rest; the key and active run (104518f) separates the second.

Step 2, done: a hard 15 s cap from a background thread (prints `DEADLINE`, exit 1), a plan line (`rows, drivers, sweeps, moves per driver, expected s of 15`; the probe fails if the plan is over 12 s), every driver's result printed as soon as it ends, and one `SUMMARY` line per driver (key=value with `cpu_ms_per_move`, `cpu_percent_at_100_moves_per_s`, layout, tracking updates, cursor sets per move).

Step 3, done: pointer outside the window (placement and abort), idle sweep must hover nothing, a positive control for the counters (layout, tracking updates, add and remove of a tracking area on a scratch view; the cursor hook is checked for being installed, not called, to leave the real cursor alone), rows found from their frames (DEBUG `onGeometryChange` in `HoverTracking`, so 7 rows, 45 moves instead of the fixed x = 600 sweep), a reach check at the first row's centre (printed). Each check fails with a message and exit 1. The reach check is printed but does not fail on its own; the driver verdict does.

Step 4, done: `probe-profile.sh` tags its probe with `--probe-id=<pid>` and finds and kills only that one (stale probes no longer picked); the watchdog is a loop of short sleeps (no orphaned `sleep`); a missing go file now prints `NOT seen within 30 s` and fails; unknown probe arguments fail with exit 2; the two hover tests are in one serial suite and close their windows (`isReleasedWhenClosed = false` first; without it the test process crashed); the DEBUG `.regular` policy is out of `main.swift`. Wording: `CLAUDE.md` and the code no longer say the CG driver moved the cursor; it is dropped because it reached no row.

Step 5, not possible yet: the cost per move (tracking updates ~0.77, cursor sets, hosting layout) was measured only in the earlier key-and-active run, whose REACHED is now in doubt. Not done: shrinking the probe (that needs the cause first).

# Spec proposals

None.

# Questions

## Which variant may run next?
From: the follow-up task, step 1/5. Without a driver that reaches the rows nothing can be isolated.
- [ ] A: Variant B once: visible window in the far corner, no focus, 15 s cap.
- [ ] B: Re-run the key and active setup of 104518f (takes focus) with the new self-checks, when Bo agrees, to see whether it still reaches with the real pointer outside the window.

# Worth checking

- `CommandLine.arguments` is read at several places in the probe (sweeps, driver, visible); fine for a debug tool.
- The first reach check uses `window.sendEvent` only.
- The `--hover-variants` argument is accepted by the probe, so the earlier variant switches still combine with it.
