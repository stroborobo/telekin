# Telekin 1.9.0

## T1 Core: per-type choices and settings file version 6
- [x] `GeneralChoice`, `DeviceSettings.generalChoices`, `KnownApp.includeGeneralDefault`, `AppState.includesGeneral(_:on:)`.
- [x] `.setIncludeGeneral(DeviceType, bundleID:, include:)`; removal of an app or type drops its choices.
- [x] Settings file version 6, v5 migration with backup, validation.
**Verification:** `make test`.

## T2 UI callers
- [x] switch, tap badge, compatibility block, previews use the page's device type.
**Verification:** `make check`, `make app`.

## Checkpoint
- [x] tests, check, app green.

## T3 Version 1.9.0, docs, report
- [x] `Info.plist`, README, DECISIONS, report, message.
