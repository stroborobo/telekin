---
type: report
description: "An opt-in harness (make probe-ui) is ready that drives the pointer in-process through the Settings rows and counts layout, tracking updates and cursor sets per move; written, not run."
created: 2026-11-24T20:29:54+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

`make probe-ui` exists, compiled, and was NOT run (no window may open now). `make test` (8 tests, the harness reported as skipped) and `make check` are green. Follow-up to `reports/2026-11-24 2001 telekin build - hover variants switchable at launch.md`.

What it is (`Tests/TelekinTests/PointerHarnessTests.swift`, suite `PointerHarness`, enabled only with `TELEKIN_UI_PROBE=1`):
- Hosts `SettingsView` (sample data, no settings file) in a visible, key window in the bottom right corner, app set to `.accessory`, `acceptsMouseMovedEvents` on.
- Sends the same sweep (x 600, every 6 pt down the rows, 40 ms run loop per move) with three drivers: `window.sendEvent(mouseMoved)`, `NSApp.postEvent(mouseMoved)`, `CGEvent.postToPid(own pid)` at the converted global point. Plus an idle control (same settles, no events).
- Counts per driver (reusing `AppKitCounts`): layout passes (hosting root separate), `updateTrackingAreas`, `NSCursor.set`, row bodies, main-thread CPU. New DEBUG counter `RowProbe.pointerHovers` counts the rows' own SwiftUI `onHover` calls (not the stand-in notification).
- Telling "reached" from "no effect": a driver is `REACHED tracking` only if `pointerHovers` rose. Otherwise `NO EFFECT`, and its counts mean nothing. The test fails (non-zero) when no driver reached tracking.
- Rules for when to run it: new section "UI performance" in `CLAUDE.md`. It takes focus, so only when Bo is away or agrees.

Run later (Bo away from the Mac):

```bash
make probe-ui
```

Expected output (`PROBE pointer:` lines): window key/visible/active, the hosting view's tracking area options, then one line per driver: moves, row onHover calls, layout (hosting), tracking updates, cursor sets, row bodies, CPU, and the verdict. For each reached driver a line with per-move values against the idle CPU. Reading: reached with layout/tracking updates/cursor sets per move near 1 reproduces the live churn, and the variants of the previous report can then be compared in-process; reached with 0 means the cost needs the real cursor image path; no driver reached means in-process driving does not work and the question stays open.

# Spec proposals

None.

# Questions

None.

# Worth checking

Not verified without running it:
- Whether any driver reaches SwiftUI's tracking (an earlier alpha-0, never-key window failed with the first two; a key, on-screen window may differ).
- Whether `CGEventPostToPid` to the own pid works without the Accessibility grant, and whether it also moves the real cursor (the test process may not be the one the permission applies to).
- Whether the window really becomes key and active from a `swift test` process; the first PROBE line prints it.
- The counters swizzle the base `NSView.updateTrackingAreas` and `NSView.layout`; a subclass override that does not call super is not counted (the hosting root counts by class name).
- Step of 6 pt and 40 ms per move are guesses; the per-move averages scale with them.
- Decision: the harness is a Swift Testing suite (skipped by default) and not a separate script, to reuse the counters, the sample data and the build; `make test` shows it as skipped.
