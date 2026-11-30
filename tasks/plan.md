# Implementation Plan: Telekin 1.6.0

Spec snapshot: source commit `b53fb07` (`spec/files/Telekin - Spec.allium` 1.6.0, `Telekin - UI.yaml`: DD-30, DD-31).
The 1.5.1 plan (all tasks done) is in git history. Tests: `make test` (`swift test`); build: `make app`; checks: `make check`.

## Overview

Four spec changes since 1.5.1:

1. **include_general** (DD-30): `KnownApp.includeGeneral`. While an app with it off is in front, no general mapping and no
   general extra modifier applies, and neither counts for tap-only. Switch at the "All Apps" header in the app's view;
   off for an app added while it declares a games category. Settings format version 5 (`settings.v4.json` kept).
2. **Action Ignore**: `Effect.ignore`, fits every input (also a free stick), sends nothing, still replaces a general
   mapping and its modifiers still count. Menu item "Ignore" (symbol `nosign`) in an app's scope.
3. **shown_name** (DD-31): vendor prefixes `Microsoft`, `Adobe`, `Google` cut (`Config.appNamePrefixes`); scope bar,
   `»` menu, Move to / Copy to sorted by it with `localizedStandardCompare`.
4. **Remove in the app item's context menu** in the scope bar (same confirmation as `⋯` > Remove).

## Dependency graph

```
Config.appNamePrefixes ── KnownApp.shownName ── ScopeBar/LayerList/menus show + sort (T4)
KnownApp.includeGeneral ── scope-aware matching (isInScope, chainMeaning, applying, tapOnly, extra modifiers) (T2)
        │                    ├── Reducer setIncludeGeneral, addKnownApp(isGame) (T2)
        │                    ├── SettingsFile v5 (T3)
        │                    └── UI: header switch, hidden general rows/chips, hint text (T6)
Effect.ignore ── Mapping.isValid, ActionEvents, effect menu + row (T1) ── preview (T7)
RunningApp.isGame (Edge/Apps.swift) ── AddKnownApp (T5)
```

Matching is one place: `isInScope`/`chainMeaning` in `ChainMeaning.swift` and the `DeviceSettings` functions in
`Model.swift`. A `general: Bool` parameter (app in front includes general) is threaded through; no second copy of the rule.

## Architecture decisions (open points, decided per the Decision rules)

- `KnownApp.includeGeneral` decodes as `true` when missing (a v4 file reads as it is); always encoded in version 5.
- `AppState.generalLeftOut` (computed from `apps` and `frontAppID`) feeds `applying`/`applyingExtraModifiers`; views pass the
  shown app's flag. No cache (the existing rule in `ChainMeaning.swift`).
- `is_game` comes in through `RunningApp.isGame`, read with the running apps via `GameWatcher.category(of:)`; the reducer
  action becomes `addKnownApp(bundleID:name:isGame:)`.
- `shownName` lives in `TelekinCore` beside `KnownApp` (pure, tested); the prefix list is `Config.appNamePrefixes`.
- SetIncludeGeneral ends a running action of a general mapping that stops applying through the existing
  MappingStopsApplying path (checked in T2; if the path is front-app-only it is extended there).

## Task list

### Phase 1: Core behaviour
- T1 Action Ignore end to end (model, events, menu, row).
- T2 include_general in matching and reducer (`setIncludeGeneral`, `generalLeftOut`, tap-only, extra modifiers).
- T3 Settings file version 5 (`includeGeneral`, `settings.v4.json`, v4 read as it is).
### Checkpoint: Core
- `make test` green; a new core test per rule from the spec text.

### Phase 2: Apps
- T4 `shownName` + alphabetical order + prefix config; scope bar, `»`, Move to / Copy to.
- T5 `AddKnownApp(is_game)`: default off for a game.
- T6 UI: header switch, general rows and chips hidden while off, hint sentence, context-menu Remove.
- T7 Previews/Snapshots: `scope_app_without_general`.
### Checkpoint: Apps
- `make test`, `make check`, `make app`; previews render offscreen (no focus taken).

### Phase 3: Close
- T8 README/DECISIONS/Info.plist 1.6.0, report.

## Risks

| Risk | Impact | Mitigation |
|------|--------|------------|
| Threading the flag misses a caller of `isInScope`/`tapOnly` | High (wrong key fires) | One tested function; grep every caller; tests per caller path |
| Ignore on a stick input with `isValid` change breaks duplicate/status logic | Med | Tests in MappingStatusTests |
| A real window cannot be checked without taking Bo's focus | Low | Offscreen previews; interactive check goes on Bo's test list |
| Games-category read for a not-running app is not needed (only at add) | Low | Read at add from the running app only |

## Open Questions

None that block. Candidates for *Worth checking*: sort uses `localizedStandardCompare` on `shownName` only (ties: order of
`apps`); the hint text variant "Nothing from All Apps works here." applies to the app's empty hint only.
