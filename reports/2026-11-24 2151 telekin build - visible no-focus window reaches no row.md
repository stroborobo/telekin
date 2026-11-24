---
type: report
description: "Variant B (visible window, no focus, far corner) run once: both in-process drivers reached no row, so no-focus in-process hover does not work as built; nothing focus-taking was run."
created: 2026-11-24T21:51:59+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Variant B ran once (visible window, alpha 1, far screen corner, pointer outside, accessory app started with `open -g`, never active or key): setup valid, counters positive control ok, 7 rows, idle sweep 0 hovers, reach check at the first row's centre 0 onHover calls, `window.sendEvent` 45 moves and `NSApp.postEvent` 45 moves both 0 onHover calls, all counts 0: NO EFFECT, RESULT FAIL. Follow-up to `reports/2026-11-24 2150 telekin build - probe checks itself, no-focus drivers reach nothing.md`. No code changed in this run; nothing committed besides this report.

Meaning: with the probe as built, in-process events do not reach SwiftUI's row hover in a non-key, non-active window, visible or not. So window visibility is not the cause (variant A and B agree). What is left (inferred): the window not being key or active, or the earlier REACHED in 104518f being the real pointer over the window (the self-checks now rule that out for these runs). The cheapest separating run is the key and active setup of 104518f with the new self-checks (real pointer outside the window, idle 0 hovers, rows from frames), which takes focus; per the instruction I did not run it. Step 5 (isolating the per-move cost) therefore did not start.

# Spec proposals

None.

# Questions

## Run the focus-taking setup once to settle it?
From: the follow-up task, step 1. The no-focus variants are exhausted.
- [ ] A: Yes, once, when Bo agrees: re-add activation and key window as an opt-in flag (`--focus`), run with the self-checks, 15 s cap.
- [ ] B: No: treat in-process hover as not reproducible without focus, and measure the real app with Bo's pointer (the profile of the concept session).

# Worth checking

- A third no-focus idea, untried: deliver the event through the hosting view's own tracking-area owner (`mouseMoved:` on the SwiftUI tracking view) instead of `window.sendEvent`; it skips AppKit's tracking logic, which is what the probe is meant to include, so I did not build it.
