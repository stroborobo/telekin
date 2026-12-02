# Implementation Plan: Telekin 1.8.0, Duplicate and renamed record items

Snapshot: spec 1.8.0, source commit `7e99a41e83ba452c3de588e4326d0ecfce23203f` (was 1.7.0, `507d595`). The diff
against the last snapshot is small: one new rule, one new context menu item, three renamed menu labels, one reworded
comment (battery matching; no code change). The Mockup change is the same rename.

## What changes

| Spec | Code |
|---|---|
| `rule DuplicateMapping` (requires no running recording; creates an exact copy, same owner and `for_app`, `enabled: false`) | new Core event `.duplicateMapping(UUID, newID: UUID)` in `Sources/TelekinCore/Reducer.swift`, beside `.copyMapping` |
| UI.yaml `row.context_menu`: item "Duplicate" after Enable / Disable | `contextMenu` in `Sources/Telekin/UI/LayerList.swift` |
| "Record on Controller…" → "Record Controller…" (context menu, input menu) | `LayerList.swift`, `Menus.swift` (label and doc comment) |
| "Record Keys…" → "Record Keyboard…" (key menu, context menu) | `LayerList.swift`, `KeyMenu.swift` |
| Surface `DeviceSettings` offers `DuplicateMapping(user, m)` | covered by the context menu item |
| Battery comment reworded | none (the code already matches by name) |

Not in the spec, so unchanged: help texts and `.help(...)` titles in `MappingRowView.swift` (a grep shows no old label there;
checked in T2).

## Architecture decisions

- Duplicate is a Core event, not a shell-side `addMapping` + field copy: the rule is Core logic, the reducer is where
  `placeable`/recording guards and `MappingStopsApplying` live, and Copy already works this way. Smallest scope: it
  copies `copyMapping`'s shape without `to`/`replace`.
- The caller passes `newID`, as for `copyMapping`, so the reducer stays pure.
- No confirmation, no replace question (spec: "Nothing is asked").
- The copy is `enabled: false`, so it never runs and never adds to the chain's duplicates; `applyingMappings` already
  skips disabled rows.

## Decisions on open points (Decision rules: open, recorded in the report under *Worth checking*)

1. **Where the copy goes in the list:** appended to the end of the device's mappings, like `copyMapping`. The spec only
   says "in the same place" (same owner, same scope). The list is shown sorted by the view where it matters; if the view
   sorts, the position follows it.
2. **Follow the new row:** emit `.followRow(newID, focusAction: false)` as copy does, so the new row scrolls into view.
   The spec is silent.
3. **Menu position:** after Enable / Disable, before Move to, as in UI.yaml.
4. **Duplicate while the row has no input or action:** allowed (an exact copy); the spec has no requirement.

## Dependency graph

```
Reducer event .duplicateMapping  ──► context menu item (LayerList)
Renames (Menus, KeyMenu, LayerList)   independent of the above
                                       │
                         version / README / DECISIONS / report (last)
```

## Task list

### Phase 1: Duplicate, end to end
- T1 Core: `.duplicateMapping` event, test-first (tests in `Tests/TelekinCoreTests/AppMappingTests.swift`).
- T2 UI: "Duplicate" in the row context menu; renames of the three record labels in all menus (one commit each, or one
  if small).

### Checkpoint: after T1-T2
- `make test`, `make check` green; `make app` builds.

### Phase 2: Visible proof and bookkeeping
- T3 Snapshot of the context menu if the snapshot tool can show it, otherwise a text check of the labels; version 1.8.0
  (`Info.plist`), README line (spec 1.8.0, source commit), `docs/DECISIONS.md` (per-version note, decision entries,
  status counts), run report.

### Checkpoint: complete
- Tests and `make check` green, labels grep clean, report committed.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| SwiftUI `.contextMenu` cannot be rendered by the snapshot tool | Low | check the labels by grep and a Core test; list "context menu look" on Bo's test list in the report |
| A shell test or snapshot names the old labels | Low | grep before and after; `make test` |
| Duplicate of a mapping while a mapping is running | Low | the copy is disabled; `MappingStopsApplying` is unaffected |

## Simplifications from planning

None. The spec change is small and cheap.

## Open Questions

None that the Decision rules do not settle (see the four recorded decisions).
