---
type: report
description: "Hovering a mapping row no longer re-evaluates the row's view; whether Telekin's CPU while the pointer moves over the rows drops is not shown yet."
created: 2026-11-24T19:40:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Hovering a mapping row no longer re-evaluates the row's view; whether Telekin's CPU while the pointer moves over the rows drops is **not shown**: the probe's CPU numbers are too noisy to tell. Version 1.5.0, commit `791833f`. Nothing installed, nothing quit, no synthetic input to the real screen, no real settings file (probe store from `Sample` states).

- **Cause found:** the hover state was `@State` inside `MappingRowView`, so each enter or leave evaluated that row's whole body (chain chips with their menus, action, trailing). Measured: 1.0 row body per hover change on 1.5.0.
- **Fix** (`UI/MappingRowView.swift`): `HoverTracking` (a `ViewModifier` with the `@State`, the hover background and `onHover`) hands the state down through an environment key; `HoverReveal` (a small leaf view) is the only reader and sets the opacity/hit testing of the hover controls and the Override button. Highlight and selection colours still win over the hover tint. Measured after: 0.0 row bodies per hover change.
- **Test:** `Tests/TelekinTests/HoverProbeTests.swift` hosts `SettingsView` in an invisible window (alpha 0, never key) and counts `MappingRowView.body` evaluations per hover change; it fails if one is evaluated. AppKit hover can't be driven from a test (`sendEvent(mouseMoved)` and calling the hosting view's mouse methods did nothing), so a DEBUG notification (`RowProbe.hover`) stands in for the pointer and drives the same state. `HOVER_LOOPS=n` repeats the sweep for timing (PROBE lines). `make test` 6 + 485 tests green, `make check` passes (a first draft imported Combine into the UI folder and R5 caught it; the hook uses `NotificationCenter` now).
- **CPU numbers (debug build, main-thread CPU time per hover change minus an idle control, Mac busy with other work, so noisy):**

| | row bodies per change | ms per change, 6 paired runs |
|---|---|---|
| 1.5.0 | 1.0 | 10.4, 4.8, 4.0, 4.1, 3.1 |
| fixed | 0.0 | 5.3, 7.6, 2.5, 4.6, 0.5 |

  The medians (4.1 against 4.6) show no clear gain. So the row body is not what costs 30–40 %. A `sample` of the probe process showed the main thread's time in `AG::Graph::propagate_dirty` and `UpdateStack::update` (AttributeGraph), not in our code; I could not attribute it further.
- **Open, not done:** the real cause of the 30–40 % is still unknown. Candidates not tested: the `LayerList` `GeometryReader` and `LazyVStack` re-evaluating on any hover-driven invalidation, the `onDrag`/`contextMenu`/`onTapGesture` stack on each row, and the cost of the real window's drawing (the probe's window is not drawn to screen). It needs a measurement in the live app: Instruments' SwiftUI template (View Body, Time Profiler) with the pointer moved by Bo, or a build with the row's `.onDrag` and `.contextMenu` removed to compare.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The fix is kept although it is not shown to cut CPU: it removes real work (one row body per hover) and the test pins it. Revert if it gets in the way.
- `RowProbe` (DEBUG only) is in `MappingRowView.swift`: a body counter and a notification name; release builds contain neither.
- The status-file write the hook asked for was refused by the permission check (outside this repo), so none was kept.
