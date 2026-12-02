# Implementation Plan: Telekin 1.9.0, the All Apps switch per controller type

Snapshot: spec 1.9.0, source commit `fc1e17db1252c511771672bb9283af5444994d31` (was 1.8.2, `215f25e`). Changes:
`KnownApp.include_general` becomes `include_general_default`; the user's choice is a `GeneralChoice` per device type
(`SetIncludeGeneral(user, known, app, include)`); `general_left_out` moves to the device type (the choice wins, else the
app's default, also on a type set up later); `RemoveDeviceType` and `RemoveKnownApp` delete choices; the settings file
goes to version 6 (v5 kept as `settings.v5.json`; a v5 file reads with each app's value as its default and no choices).

## Design

- Core: `GeneralChoice(app, include)`; `DeviceSettings.generalChoices` (written only when non-empty, at most one per app);
  `KnownApp.includeGeneralDefault`; `AppState.includesGeneral(_:on:)` is the one place that says it (choice, else default,
  nil or unknown app: true), read by `applyingMappings(of:)`, `modifierInputs(of:)` and the views.
- Event `.setIncludeGeneral(DeviceType, bundleID:, include:)` replaces the app's choice on that type only. Refused while a
  recording runs, for an unknown app or an unlisted type. `MappingStopsApplying` already ends the actions that stop applying.
- `SettingsFile`: version 6, `migrateVersionFive` (rename `apps[].includeGeneral`, backup, refuse a v5 file that already
  has the new fields), checks (choice for an unknown app, two choices for one app).
- UI: the switch, the row's tap badge and the compatibility block ask `includesGeneral(scope, on: the page's type)`.

## Tasks

- T1 Core model, reducer and settings file, test-first (`AppMappingTests`, `StorageTests`, `InputFileTests`).
- T2 UI callers (`LayerList`, `MappingRowView`, `DevicePage`, `Previews`).
- Checkpoint: `make test`, `make check`, `make app`.
- T3 Version 1.9.0, README, DECISIONS, report.

## Open points decided (Decision rules: open)

- The switch on a detected-only type: the spec does not say whether it sets the type up. The choice must be stored, and
  only configured types are, so it sets the type up as `AddExtraModifier` does. Also a *Question* in the report.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Migration loses a v5 setting | High | a v5 file is copied to `settings.v5.json` first; tests read a v5 file, check the backup and the rewrite |
| Tests touching Bo's real settings | High | `SettingsFile` tests use temporary directories only |

## Simplifications from planning

None.
