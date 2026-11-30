# Telekin 1.6.0

## T1 Action Ignore end to end
- [ ] `Effect.ignore`; `Action.kind` unchanged; `Mapping.isValid`: kinds match or effect is ignore (stick too)
- [ ] ActionEvents: start/end/tap produce no event; mapping still replaces the general one and its modifiers count
- [ ] Effect menu: separator, "Ignore" (`nosign`), shown in an app scope, and under All Apps for a row that has it; row shows symbol and "Ignore"
- [ ] Verify: tests in ActionEventTests, MappingStatusTests, AppMappingTests; `make test`
- Files: Model.swift, ActionEvents.swift, Menus.swift, MappingRowView.swift, tests (S/M)

## T2 include_general in matching and reducer (dep: none)
- [ ] `KnownApp.includeGeneral`; `AppState.generalLeftOut`; `applies`/`applyingExtraModifiers`/`tapOnly`/`chainsUsingAsModifier` honour it
- [ ] `setIncludeGeneral` (guard: no recording); a running general action ends when it stops applying
- [ ] Verify: tests per spec rule (general off in front app, others unaffected, extra modifiers, tap badge); `make test`
- Files: Model.swift, ChainMeaning.swift, Reducer.swift, tests (M)

## T3 Settings file version 5 (dep: T2)
- [x] Write version 5 with `includeGeneral`; v4 read with all true, `settings.v4.json` kept; unknown-field check still strict
- [ ] Verify: SettingsRuntimeTests/InputFileTests for v4 migration, round trip, older-binary refusal text; `make test`
- Files: SettingsFile.swift, tests (S)

## Checkpoint: Core
- [ ] `make test` green

## T4 shownName and alphabetical order (dep: none)
- [ ] `Config.appNamePrefixes`; `KnownApp.shownName` (first prefix + space, case-sensitive, whole name if nothing left)
- [ ] Order by `localizedStandardCompare` of shownName in scope bar, `»`, Move to / Copy to; labels use shownName
- [ ] Verify: ConfigTests/AppMappingTests; `make test`
- Files: Model.swift, Config.swift, ScopeBar.swift, LayerList.swift, DevicePage.swift (M)

## T5 AddKnownApp is_game (dep: T2)
- [ ] `RunningApp.isGame`; `addKnownApp(..., isGame:)` sets `includeGeneral = !isGame`; known apps unchanged
- [ ] Verify: reducer test both cases; `make test`
- Files: Model.swift, Reducer.swift, Edge/Apps.swift, DevicePage.swift (S)

## T6 UI: header switch, hidden general part, context-menu Remove (dep: T2, T4)
- [ ] "All Apps" header in an app's view: mini switch in the enabled column, header text is the label, no tooltip; sends setIncludeGeneral
- [ ] Off: general rows and general chips hidden, no Replaced/tap badge from general; hint ends "Nothing from All Apps works here."
- [ ] Scope item context menu "Remove “<app>”…", same confirmation; selected app removed → All Apps
- [ ] Verify: `make test`, `make app`; previews (T7); interactive check on Bo's test list
- Files: LayerList.swift, MappingRowView.swift, ExtraModifiers.swift, ScopeBar.swift, SettingsView.swift (M)

## T7 Preview scope_app_without_general (dep: T1, T6)
- [x] Preview: app rows, an Ignore row, header with switch off, nothing below; rendered offscreen
- Files: Previews.swift, Snapshots.swift (S)

## Checkpoint: Apps
- [ ] `make test`, `make check`, `make app`

## T8 Docs and version
- [ ] Info.plist 1.6.0; README (spec commit `b53fb07`, features); docs/DECISIONS.md entries for open decisions
- [ ] Report in `reports/`, commit, SendMessage to the caller
