---
type: report
description: "Telekin 1.6.0: an app can leave out All Apps with a switch at its All Apps header (off for games), a new action Ignore, apps sorted by name with vendor prefixes cut, and Remove in an app item's context menu."
created: 2026-11-30T15:51:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: b53fb0712deee12f11b7167c258e99b322d76325
agent: claude/claude-sonnet-5-5
---

# Result

An app can now leave out all general mappings and extra modifiers, and a mapping can be set to Ignore.

Spec 1.6.0 is implemented, one commit per task (`tasks/todo.md`). `make test` passes (516 core tests, 29 shell tests), `make check` holds, `make app` builds (version 1.6.0). The new preview `device: scope, app without general` renders offscreen as the spec describes (snapshot `device-scope-app-without-general`). Not run: `make probe-ui`, `make live-check`, the running app with a controller, so none of the menus or clicks below were tried by hand.

| Spec | What changed | Where |
|---|---|---|
| `include_general` (DD-30) | `KnownApp.includeGeneral`. While an app with it off is in front, no general mapping applies and no general extra modifier or general mapping counts as a modifier or for tap-only. `isInScope` stays the one place; `chainMeaning`, `applying`, `applyingExtraModifiers`, `tapOnly`, `chainsUsingAsModifier` take `generalCounts`, which callers get from `AppState.includesGeneral(app)`. Event `setIncludeGeneral`. A running general action ends when it stops applying (existing MappingStopsApplying loop, tested). | `Model.swift`, `ChainMeaning.swift`, `Reducer.swift`, `AppMappingTests` |
| AddKnownApp `is_game` | `RunningApp.isGame` (from `GameWatcher.category(of:)`) → `addKnownApp(…, isGame:)` → `includeGeneral = !isGame`. Known apps keep including. | `Apps.swift`, `Reducer.swift`, `DevicePage.swift` |
| Format version 5 | `includeGeneral` always written; a version 4 file loads with every app including, and is kept as `settings.v4.json`; `includeGeneral` inside a version 4 file is an unknown field; version 6 is refused. | `SettingsFile.swift`, `StorageTests`, `InputFileTests` |
| Action Ignore | `Effect.ignore`: valid on every input (free stick and directions too), sends nothing, still replaces a general mapping with its chain, its modifiers still count. Effect menu: separator and "Ignore" (`nosign`) in an app's scope; under All Apps only on a row that already has it. | `Model.swift`, `ActionEvents.swift`, `Menus.swift`, `MappingRowView.swift`, tests |
| `shown_name`, order (DD-31) | `Config.appNamePrefixes` (Microsoft, Adobe, Google); `KnownApp.shownName()`; `AppState.appsByName` (`localizedStandardCompare`) feeds the scope bar, the » menu and Move to / Copy to; Remove texts use the shown name. | `Config.swift`, `Model.swift`, UI files, `AppMappingTests` |
| UI | Mini switch at the start of the "All Apps" heading in an app's view; off hides the general rows and the general chips; the empty hint ends "Nothing from All Apps works here."; Remove “<app>”… in the app item's context menu with the toolbar's confirmation (the selection falls back to All Apps only when the removed app was selected). | `LayerList.swift`, `ScopeBar.swift`, `ExtraModifiers.swift`, `SettingsView.swift`, `DevicePage.swift` |

Docs: README (spec commit, `settings.v4.json`), `docs/DECISIONS.md` (status, 1.6.0 entry), `Info.plist` 1.6.0.

# Spec proposals

## Say whether the All Apps heading shows without general rows
- Where: `Telekin - UI.yaml`, `layers.scope.app.general.include`.
- Proposal: add "the heading and its switch are shown also when there is no general mapping".
- Reason: the code shows them always (see Worth checking); the spec only says the header stays when the switch is off.

# Questions

None.

# Worth checking

- The "All Apps" heading and its switch are always shown in an app's view, also with no general mapping. Reason: a game starts with the switch off and the switch is the only way back (Decision rules: the purpose on first use beats the old "only with general rows" shape).
- Switching off ends a running general action through the existing MappingStopsApplying loop; no separate code.
- Apps with the same shown name keep the order they were added (spec silent).
- The menu behind "+" lists running apps by their full name: `shown_name` is defined for `KnownApp` only.
- `minimumChainWidth` (column width estimate) ignores `generalCounts`; it only over-estimates the width, never changes behaviour.
- `is_game` is read from the running app when it is added, with the same category check as the game hold.
- Not tried by hand (Bo's test list): clicking the switch, the context menu Remove and its confirmation, the Ignore menu item, a game added with the switch off, a real controller in an app that leaves out All Apps.
