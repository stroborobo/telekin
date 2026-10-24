---
type: report
description: "Switching between controllers in Settings takes about 40 ms instead of 110 ms (12 rows) and no longer grows with the number of mappings; the first opening is about 240 ms instead of 470 ms."
created: 2026-10-24T21:25:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

Switching between controllers in Settings takes about 40 ms instead of 110 ms (12 rows) and no longer grows with the number of mappings; the first opening is about 240 ms instead of 470 ms.

Follow-up run to `2026-10-24 2055 build build - steady state and lazy rows measured.md`; no new snapshot. Commit: `perf(window): lazy rows, page switching and opening no longer grow with the row count` (`Sources/Telekin/LayerList.swift`). 172 tests green.

All numbers: release `make app` bundle in a worktree, copies of Bo's settings (12 rows per device) and synthetic copies with 50 and 100 rows per device, HID and key output off, fresh copy per run.

## Before and after

Time from changing the selection until the page is laid out and drawn (`switch`), median of the runs of one process; "first switch" is the first ever switch to the other device (its page is built for the first time):

| rows per device | before: switch | before: first opening | after: switch | after: first switch | after: first opening |
|---|---|---|---|---|---|
| 12 (Bo) | 110–117 ms | 462–472 ms | 37–46 ms | 93 ms | 237–246 ms |
| 50 | 436–458 ms | 882–946 ms | 49–54 ms | 119 ms | 226–243 ms |
| 100 | 951–984 ms | 1454–1557 ms | 42–49 ms | 112 ms | 232–236 ms |

Switch to General: 41–59 ms before and after (the shell, nothing of the rows). Switch from General back to a device page: 176 ms before, 73–86 ms after at 12 rows.

## Where the time went

- Switching rebuilds the whole detail page; with every row built at once that is ~9 ms per row.
- The many `Menu`s are not the cause. With every `Menu` replaced by its label (contents never built) the switch took 92 instead of 110 ms at 12 rows (−15 %); on top of lazy rows menus cost nothing measurable (36 vs 38 ms). So the menus stay as they are: "build menu contents only when opened" is not worth a change.
- Keeping both pages alive (ZStack) was not tried: lazy rows already make a switch cost the same for 12 or 100 rows, and ZStack has the `.sheet` caveats.

## What changed

- `LayerList`: `LazyVStack` for the layers and for the rows of a card. Only the rows on screen are built. The columns are computed from data and window width, not from measuring rows, so alignment is unaffected.
- `follow_row`: `ScrollViewReader.scrollTo(rowID)` cannot find a row inside a lazy card that is not built yet (tried: a moved row at the bottom of 100 rows stayed off screen). `LayerList` now scrolls to the row's layer first (a direct child of the outer lazy stack, so its rows get built) and 0.1 s later centres the row. The layer is looked up in the current store state, not in the closure's captured copy (that one still had the row in its old layer and scrolled to the top).

## P6 and layout, checked on the real window (PNGs and scroll positions from the probe, 50 and 100 rows)

- A new row ("+") at 100 rows: selected, scrolled into view in the middle of the list, highlighted. Same as before the change.
- A row moved to the last layer (chain X+Y+B): scrolled to the bottom, selected, its layer title and card visible, the stick section below it. At 50 rows (y=3083 of 3539) and 100 rows (y=6426 of 6882) likewise. Before the change the same case scrolled too (eager), and the lazy version without the layer step did not.
- Layer cards (rounded background and border), dividers, stick section: look the same in the screenshots.
- Not looked at: the scroll bar itself (the PNGs do not show it). Measured instead: the scroll view's content height is estimated while rows are unbuilt. At 100 rows it reads about 7800 pt right after opening and settles near the real ~4000–6900 pt as rows are built, so the scroll bar thumb is about half the real size at first and can change length while scrolling. At 12 rows the difference is small. This is the price of lazy rows; a fixed row height would remove it but rows have no fixed height today.
- Not tested: keyboard (Delete, Space) after scrolling far, key recording in a row that was scrolled in, switching while a sheet is open. They use state held in the parent (`selection`, `keyRecordingRow`), which lazy does not touch.

## Rules

- Bo's `~/Library/Application Support/Telekin/` was not touched; every instance got a copy via `TELEKIN_PROBE_SETTINGS`. A probe instance saves its edits to the file it is given: the first `follow` runs changed the synthetic copies, so I regenerated fresh copies per run; the earlier timing numbers used unmodified copies.
- HID input and key output are off in every probe instance; all probe instances are killed, the worktrees are removed.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Scroll bar behaviour (see above): look at it once in the installed app with Bo's own settings (12 rows per device, so a small effect).
- The first switch to the other device still takes ~100 ms (its page is built once); later switches ~40 ms. A hidden pre-build of the second page would remove that; not done.
- Nested `LazyVStack` (cards inside the layer stack) gives the flat cost; a single flat lazy stack would be cheaper still for very many layers but breaks the per-layer card background, so I left the structure.
