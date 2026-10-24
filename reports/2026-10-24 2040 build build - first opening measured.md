---
type: report
description: "Measured: the first Settings opening (~0.5 s) is SwiftUI laying out the mapping rows, not slow code of ours; preloading it hidden costs about 50 MB and no idle CPU."
created: 2026-10-24T20:40:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

Measured: the first Settings opening (~0.5 s) is SwiftUI laying out the mapping rows, not slow code of ours; preloading it hidden costs about 50 MB and no idle CPU.

Measure-only run after `2026-10-24 2020 build build - settings title right on first opening.md`. No change to the app; only `probe/`. All numbers: `make app` bundle (release), Bo's real `settings.json` copied (12 mappings per device), 3–5 runs each (they differ by a few ms), M-series Mac, installed Telekin running at the same time.

## 1. Where the first opening goes (full SettingsView, 12 rows per device)

| Step | ms |
|---|---|
| `NSHostingController(rootView:)` (our views not yet evaluated) | 1 |
| `NSWindow` created and controller attached (SwiftUI builds and lays out the whole tree here) | 462–472 |
| explicit layout afterwards | 0 |
| `makeKeyAndOrderFront` (incl. activation) | 25–44 |
| first draw | 5 |
| **Total** | **≈ 510** |

The ~690 ms measured before in `showSettings` also contained the permission-prompt opening and the app's own startup activity; the split here is cleaner.

## 2. Framework warm-up versus our views (first SwiftUI window in the process)

| First window shows | window step | show | draw | ≈ total |
|---|---|---|---|---|
| empty `Text` | 20–28 | 29–37 | 1 | ~55 |
| sidebar only | 39–53 | 27–35 | 2 | ~85 |
| device page only (`DeviceDetail`, 12 rows + stick section) | 226–254 | 23–46 | 10 | ~350 |
| full `SettingsView` | 462–472 | 25–44 | 5 | ~510 |
| full, 0 mappings | 139–157 | 25–37 | 3 | ~180 |

SwiftUI warm-up for a first window is about 55 ms. The rest is ours in the sense of "our view structure", mostly the mapping rows (about 300 ms for the page, the remaining ~150 ms for `NavigationSplitView` with sidebar, toolbar and the page inside it).

## 3. Which part, and scaling with rows

| Rows per device (×2 devices exist, one page shown) | window step ms | show | draw |
|---|---|---|---|
| 0 | 139–157 | 25–37 | 3 |
| 12 (Bo) | 462–472 | 25–44 | 5 |
| 50 | 882–946 | 56–75 | 9–10 |
| 100 | 1454–1557 | 95–109 | 16–17 |

About 14 ms per row at 50–100 rows, ~27 ms per row for the first 12 (menus and first-use warm-up). Linear, no cliff. A sample of the main thread (100 rows) shows the time inside `NSHostingView.layout()` → `ViewGraphRootValueUpdater.render` → `ViewGraph.updateOutputs` (SwiftUI/AttributeGraph/AppKit); no frame of ours reaches 15 ms (1 sample = 1 ms). In particular `KeyboardLayout.letters/digits/punctuation` (UCKeyTranslate) cost 0.13 ms per call for all three, so the per-row key menus are not the cause.

So: no slow code of ours; the cost is how many SwiftUI views the page has (each row: switch, keycaps with menus, chips, tap badge, status symbol, hover button). A lazy list would not help much on its own: `List` is already lazy in principle, but the layout of the shown rows and the menus' content still goes through the view graph. Not tried, since the task was to measure.

## 4. Preloading (window built hidden at launch)

| State of the app after 10 s idle | resident | footprint | idle CPU |
|---|---|---|---|
| window never opened | 50 MB | 13 MB | 0.0 % |
| window built, hidden | 114 MB | 65–66 MB | 0.0 % |
| window built and shown | 121 MB | 70 MB | 0.0 % (nothing changes) |

Showing a preloaded (hidden) window: `makeKeyAndOrderFront` 29–35 ms + draw 2 ms, against ~510 ms lazy. Building it hidden at launch costs the same ~470 ms once, on the main thread, at startup (the menu bar item would be unresponsive for that moment unless it is deferred a second or so, which is what the probe did). The Joy-Con input is processed on the main run loop too, so a button pressed in that half second waits.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Verdict: expected for this view structure, not a bug. Lazy stays acceptable: ~0.5 s with 12 rows per device, the cost grows ~14 ms per row, so Bo's file would need ~100 rows for a second and a half.
- Preload gives the first opening ~35 ms for ~+50 MB footprint (13 → 65 MB; a menu bar utility that otherwise sits at 13 MB), 0 idle CPU, and a ~0.5 s block at launch (deferrable). Bo is fine with lazy; I would not preload unless the wait bothers in daily use.
- A cheaper fix in the views (fewer SwiftUI views per row, or keycap menus built only when opened) would lower both lazy and preload cost; it needs its own run with before/after numbers.
- Not measured: the effect of a second device page (selecting L after R), Instruments-level attribution of which row element costs most, a Release build run from the installed location.
