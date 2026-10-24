---
type: report
description: "Settings opens ~40 % faster if the stick block is mounted one frame later (the Slider costs ~175 ms on first use); a controller switch no longer keeps the other controller's row selection."
created: 2026-10-24T21:21:25+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

Settings opens ~40 % faster if the stick block is mounted one frame later; nothing of the experiments is in `Sources/`, only one small bug fix.

This is an experiments-only run after `reports/2026-10-24 2055 build build - steady state and lazy rows measured.md` and `reports/2026-10-24 2125 build build - lazy rows and fast switching.md`. The app change of the latter (commit `643f395`, lazy rows) is **reverted** on main by `9d41d2a`; its patch is `probe/lazy-rows-follow-row.patch`. Main has 172 green tests, release build checked with `make app` in the worktrees. Probe windows were invisible and never activated, HID input and key output were off, Bo's settings directory was not touched (copies via `TELEKIN_PROBE_SETTINGS`), all probe instances are killed.

## Experiment 1: strip probe of the first opening (window step, 12 rows, 3 runs each, release bundle)

| Variant | Window step |
|---|---|
| Base | 433–467 ms |
| (a) `Menu { EmptyView() }`, same labels | 434–440 ms |
| (b) every `Menu` a plain label | 436–459 ms |
| (c) no rows / 1 row / 12 rows | 153–164 / 328–341 / 461–467 ms |
| no `ControllerSettings` footer (1 row / 12 rows) | 143–155 / 287–291 ms |
| rows as plain `Text` (1 / 12 rows) | 321 / 321–333 ms |
| no `Slider` (12 rows) | 299–305 ms |
| no segmented `Picker` (12 rows) | 454–498 ms |
| footer mounted one frame later (12 rows) | 276–287 ms |

- Gain: the jump of ~175 ms between no rows and one row is not the row but the first use of the **`Slider`** (dead zone) in `ControllerSettings`, which appears as soon as a row exists. Menus and their content cost nothing measurable; the rows cost ~11 ms each; the `Picker` costs nothing.
- Experiment 3 (mount hover controls later, two-phase rows) is **skipped**: (a), (b) and the plain-`Text` rows show that controls and menus are not the cost, so it could only gain a few ms per row.
- Best candidate: mount the stick block (`DevicePage.stick`) one frame after the list with `.task { ready = true }` over a placeholder of equal height (`probe/defer-stick-footer.patch`). Gain: window step 460 → 280 ms (~180 ms) on the first opening. Risk: the block appears one frame late and a first frame has the placeholder; with the footer at the end of the scroll view nobody sees it when the window opens, but a screenshot test of the page would need to wait one frame. VoiceOver and keyboard are unaffected (the block is below the list). Recommendation: **do it**, it is the only big win left that is small and local. The alternative (replace the `Slider`) changes the spec's dead-zone control; not proposed.
- Whether the same ~175 ms is paid again on a later page switch was not separately measured; the switch probe at 12 rows shows ~110 ms, so the `Slider` is warm after the first use.

## Experiment 2: flat against nested lazy list

Patches: `probe/flat-lazy-layerlist.patch` (one `LazyVStack`, layer titles and rows as direct children, one card segment per row), `probe/lazy-rows-follow-row.patch` (nested).

| | nested | flat |
|---|---|---|
| First opening, 12 / 100 rows | 239–255 / 238–252 ms | 235–243 / 221–229 ms |
| Page switch, 12 / 100 rows | ~40 / ~44 ms | ~37 / ~43 ms |
| Scroll height estimate, 50 rows at start → settled | 4112 → 3909 | 3457 → ~2130 (real ~2100) |
| `scrollTo(rowID)` | needs the layer first plus a delay | works directly |
| Scroll test (30/16/4 rows, scrolled to the bottom, last row moved to another layer, row added while at the top) | added row centred and highlighted; moved row in the new layer, correct chain | added row centred; **moved row stayed in the new layer with its old empty chain ("Choose Input") for good** |

- Gain: flat is as fast as nested and has a better scroll bar and simpler `scrollTo`. Risk: the stale row after a move across layers is a visible bug (checked up to 8.5 s later); a fix (identity including the layer) was not tried. Neither variant is as cheap as the stick deferral for the same effort; lazy rows in general gain only on large lists (switch 110 → 40 ms at 12 rows, 960 → 45 ms at 100 rows), and they cost the follow_row complexity above. Recommendation: **not now**; if rows ever go beyond ~50 per controller, take the flat variant and fix the stale-row problem first.
- Not tested for lazy variants: the highlight of a row added while it is not yet built (the row's `onChange(of: store.follow)` fires only after it exists); in the added-row screenshots it was selected but the 1 s highlight was over before the shot.

## Bug fix on main

`DeviceDetail` is the same view for every controller, so `selection`, `keyRecordingRow` and `keyDrafts` survived switching between the two Joy-Cons. They are row ids of the other controller, so Delete with the list focused could remove a row of the controller you are not looking at. Fix `199c113`: `.onChange(of: known.deviceType)` resets them in `DevicePage.swift`. `.id(type)` would also do it but costs +75 ms per switch (115 → 187 ms measured), the reset costs nothing (110 ms). Not reproduced as a deletion (that needs focus on the list after the switch); inferred from structure and the code. No unit test: it is view state.

## Common SwiftUI practices Telekin does not follow (read, not measured)

- Every `MappingRowView` observes the whole `Store` (`@ObservedObject var store`), so any state change re-evaluates every row; rows could take plain values and closures.
- The page is one eager `VStack` in a `ScrollView`; cost grows ~11 ms per row (see Experiment 2 for the lazy alternative).
- `GeometryReader` around the whole list and column widths recomputed from all mappings on each body evaluation (`minimumChainWidth` walks every row).
- `Binding(get:set:)` closures are created in the body of rows and of `ControllerSettings`.
- One `Task.sleep` per highlight instead of a single animation state.
- Arrays are re-created per body (`Array(layer.rows.enumerated())`).

None of these showed up in the measurements as a big cost; the only large fixed cost found is the `Slider`.

# Spec proposals

None.

# Questions

## Mount the stick block one frame later?
From: spec/UI.yaml, stick settings (no change to the spec, only to when it is drawn). Window step 460 → 280 ms, see Experiment 1.
- [ ] A: yes, apply `probe/defer-stick-footer.patch` (test-first with a snapshot that waits one frame)
- [ ] B: no, keep it as is

# Worth checking

- The stale row after a move across layers in the flat lazy list (Experiment 2): decides whether lazy rows are worth it at all.
- Bug fix: reset instead of `.id(type)`, because rebuilding the page costs +75 ms per switch (decided by "smallest cost"); try Delete after a switch with real focus.
- Skipped without measuring, as ordered: KeyboardLayout cache, preloading, List/Table/NSTableView, keeping pages alive, O(n²) helpers, `drawingGroup`.
- Probe copies of the settings were used for every run; the earlier runs with visible windows and HID on are disclosed in the previous reports.
