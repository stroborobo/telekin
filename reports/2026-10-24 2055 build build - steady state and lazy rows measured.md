---
type: report
description: "Measured: a hidden preloaded Settings window costs about 52 MB and nothing while idle; lazy rows would make the first opening flat at about 0.3 s whatever the row count."
created: 2026-10-24T20:55:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

Measured: a hidden preloaded Settings window costs about 52 MB and nothing while idle; lazy rows would make the first opening flat at about 0.3 s whatever the row count.

Addendum run to `2026-10-24 2040 build build - first opening measured.md`. No change to the app; only `probe/`.

## Steady state, window built hidden vs. never built

Two probe apps side by side for 3 minutes after the hidden build had finished, `top` every 5 s (36 samples each), Bo's settings copy (12 rows per device), HID and output off.

| | never built | built hidden |
|---|---|---|
| footprint (`top` MEM) | 13 MB, constant | 65 MB, constant (36 samples: 65M ±1) |
| footprint (`footprint` tool at the end) | 13 MB | 52 MB |
| resident (`ps`) | 50 MB | 114 MB |
| CPU | 0.0 % in all samples | 0.0 % in all samples |
| idle wakeups per second | 0 | 0 |
| power (energy impact) | 0.0 | 0.0 |
| threads | same | same |
| total CPU time of the process (6.5 min) | 0.11 s | 0.60 s (the one-time build, nothing grew during the sampling) |

Ongoing cost of preloading: about +40–50 MB of memory (the two footprint readings differ by 13 MB, 52 vs 65 MB; take 50 MB), nothing else measurable. The ordering matters little: a Joy-Con app in the menu bar that idles at 13 MB goes to about 60 MB.

## Lazy rows (experiment, not in the app)

`LayerList` builds `ScrollView { VStack { ForEach layers { card { VStack { ForEach rows }}}}}`, so every row is built at once. Experiment: both `VStack`s replaced by `LazyVStack` (`probe/lazy-layerlist.patch`, worktree only, since removed). First opening, window step (view build and layout), 3 runs each:

| rows per device | eager (today) | lazy |
|---|---|---|
| 12 (Bo) | 462–472 ms | 258–273 ms |
| 50 | 882–946 ms | 237–290 ms |
| 100 | 1454–1557 ms | 212–231 ms |

With lazy the time no longer grows with the rows: only what is on screen is built (about 8–9 rows). It saves ~200 ms for Bo's 12 rows and 1.3 s at 100. The ~230–270 ms left is the shell (sidebar, split view, toolbar, the visible rows).

What it could break, read from the code and not tested:

- Column alignment: not at risk. The column widths come from `columns(for:)` and `minimumChainWidth`, computed from the data and the window width, not from measuring rows; lazy rows still get the same widths.
- `follow_row` / P6 (select, scroll into view, highlight a new or moved row): `proxy.scrollTo(follow.rowID)` targets a row `.id`, now inside a nested lazy stack. SwiftUI can scroll to an unbuilt id in a lazy stack, but with nested lazy stacks and varying row heights the scroll position is estimated and may land off, and the highlight/focus of the "Choose Action" field needs the row built first (the code already waits one run-loop turn). This needs a real test in the window; I did not run one.
- Scroll bar length and jumps while scrolling: heights of unbuilt rows are estimated, so the scroll bar can change length while scrolling. Rows already built stay built (no recycling), so row state is not lost.
- Keyboard focus, Delete and Space on the selected row: the selection is held in the parent, unaffected.
- Layer card background and border: the card is one rounded rectangle around its rows; with a lazy inner stack the background still covers the whole card, which is laid out with estimated height until rows are built (no visible effect seen in the numbers, not looked at on screen).

Verdict for Bo: lazy rows would give most of the gain (about 0.5 s → 0.3 s now, flat later) without any standing cost, and are a bigger win than preloading for the same complaint; their risk is P6 scrolling, which needs a manual check. Preloading gives ~35 ms for about +50 MB. They combine: lazy first, preload only if 0.3 s still bothers.

## Rules for probe runs (from the concept session)

1. Bo's `~/Library/Application Support/Telekin/` is never touched; every mode of `settings-first-open.py` takes its settings from `TELEKIN_PROBE_SETTINGS` (copies in `/private/tmp/…/probe-settings/`). Disclosure: the earlier probes `settings-open-timing.py` and `settings-title.py` (runs before this one) opened Bo's real file for reading only; its checksum was unchanged after the first of them, and Bo reports it unchanged (19:17, 12 mappings per device).
2. HID input and posted events are now switched off in every probe mode. Disclosure: the earlier timing and memory runs of the previous report (before this change) had them on, so those probe apps could read the Joy-Con next to the installed app and post key events for pressed buttons. They ran for seconds each and showed windows with synthetic mappings (the cause of the duplicated rows Bo saw in one of them). All probe instances are killed; `pgrep` finds none.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The lazy experiment changed the layer cards too (`LazyVStack` inside the card), which only helps when a layer has many rows or the page is long; with only a few layers the outer lazy stack alone would build whole layers.
- `top`'s power column shows 0.0 for everything idle here; Activity Monitor's "Energy Impact" is the same number.
