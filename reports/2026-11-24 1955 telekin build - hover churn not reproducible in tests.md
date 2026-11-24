---
type: report
description: "No hover fix this time: a state change alone causes no hosting-view layout, tracking-area rebuild or cursor set, so the live churn comes from the real pointer; a counting probe now pins that."
created: 2026-11-24T19:55:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

No visible change: the hover CPU is not fixed. Follow-up to `reports/2026-11-24 1940 telekin build - row hover no longer evaluates rows.md`.

What was measured (new test `hoveringRowsCausesNoLayoutPass` in `Tests/TelekinTests/HoverProbeTests.swift`, swizzling `NSView.layout`, `NSView.updateTrackingAreas` and `NSCursor.set` in the test process; 14 hover changes over the populated Sample, offscreen alpha-0 window):

| Count | Idle (10 settles) | 14 hover changes |
|---|---|---|
| NSHostingView layout (root) | 0 | 0 |
| `updateTrackingAreas` | 0 | 0 |
| `NSCursor.set` | 0 | 0 |
| any `NSView.layout` | 0 | 14 (1 per change; all `_NSCoreHostingView<AppKitSwitch>`, the row's switch; 28 when run beside the other hover test) |

So a hover state change, as this build handles it, lays out only the small switch hosting view and never rebuilds tracking areas or sets the cursor. The profile's per-display-cycle `NSHostingView.layout`, `_updateTrackingAreasIfNeeded` and `-[NSCursor set]` therefore need the real pointer inside the window; they are not driven by the SwiftUI state change.

Tried and dropped: removing `allowsHitTesting(shown)` from `HoverReveal` changes none of the counts (reverted; hidden controls must stay unclickable).

Not measurable here: mouse-moved events cannot be injected into an offscreen window (earlier run: `sendEvent(mouseMoved)` does nothing), so tracking-area structure and cursor updates under a real pointer are untested. No fix was made on a guess.

Probe is committed as a test: it asserts hosting layout, tracking updates and cursor sets stay 0 per hover change.

# Spec proposals

None.

# Questions

## Which live experiment next?
From: the concept session's Time Profiler findings. One cause cannot be told apart without the real pointer.
- [ ] A: Concept session builds variants (no `.help` tooltips; no row `.onDrag`/`.contextMenu`; no `Toggle` switch) and compares Activity Monitor CPU per variant while hovering.
- [ ] B: Accept it: the cost comes from the system's enlarged custom pointer (`createImageForScale:` blur on every cursor set) and any SwiftUI window would show it.

# Worth checking

- Candidate causes by profile and not tested live: per-row `.help` tooltips (AppKit tooltip tracking areas), `.onDrag`, `.contextMenu`, the `AppKitSwitch` that lays out on every hover change, the `GeometryReader` in `LayerList`. One variant at a time, measured with the real pointer.
- Decision per Decision rules: no change without a reproducing measurement (smallest scope, checkable over prose).
- The customised pointer (`mouseDriverCursorSize` 2.0) makes every cursor set expensive; a control with the same pointer over another app's window would show the baseline.
