---
type: report
description: "The All Apps switch of an app's view is now set for each controller type on its own; an app's default (off for a game) applies where you haven't chosen, also on a controller set up later."
created: 2026-12-02T14:32:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: fc1e17db1252c511771672bb9283af5444994d31
agent: claude/claude-sonnet-5-5
---

# Result

The switch in an app's view ("All Apps" header) changes only the controller type of the page it is on. Without a choice for that type the app's default counts (on, off for an app added while it declares a games category), also on a type set up after the app was added. App version 1.9.0; 574 core and 29 shell tests, `make check` and `make app` pass.

- Core: `GeneralChoice(app, include)` in `DeviceSettings.generalChoices`; `KnownApp.includeGeneralDefault` (was `includeGeneral`); `AppState.includesGeneral(_:on:)` is the one place that decides (choice, else default; All Apps and an unknown app always count). `.setIncludeGeneral(type, bundleID:, include:)` replaces the app's choice on that type; refused while recording, for an unknown app or an unlisted type. Removing an app or a device type removes its choices. A running action of a general mapping that stops applying ends, only on the type whose switch changed.
- Settings file version 6 (`Sources/TelekinCore/SettingsFile.swift`): the v5 file is copied to `settings.v5.json`, each app's stored value becomes `includeGeneralDefault`, there are no choices; v4 and older files still migrate through it. A v5 file that already has `includeGeneralDefault` or `generalChoices`, a choice for an unknown app and two choices for one app are refused files (moved aside).
- UI: the switch, the tap badge, the drop areas and the compatibility block ask for the page's device type (`LayerList`, `MappingRowView`, `DevicePage`).
- Tests: eight new in `AppMappingTests` (per type, choice beats default both ways, later set-up type, replace, detected type, refusals, running action per type, removals), four in `StorageTests` (v5 file with backup and rename, round trip, refused files); `InputFileTests` expect version 6. All file tests use temporary directories.
- Not looked at on screen. For Bo's list: with two controller types and one app, switch All Apps off on one page and check the other page keeps its switch; a game added with Joy-Con (R) configured shows the switch off on a controller set up afterwards; start with the 1.8.3 settings file and check `settings.v5.json` appears beside the new `settings.json`.

# Spec proposals

None.

# Questions

## Does the switch on a detected, not yet set-up controller set it up?
From: Spec.allium `SetIncludeGeneral` (no `configured`) and `AddExtraModifier` (`known.configured = true`). The switch is shown on every page of an app's view, also for a controller that is only detected. The choice has to be stored, and the settings file stores only configured types. Built as: the switch sets the type up, as adding an extra modifier does.
- [ ] A: sets the type up (as built)
- [ ] B: the switch is off (greyed) until the type is configured
- [ ] C: the choice is kept for the session only, not stored

# Worth checking

- Choice storage: `generalChoices` lives in `DeviceSettings` (per configured type), which is why removing a type drops its choices without extra code.
- A choice equal to the default is still stored (the rule creates one each time); the file stays valid either way.
- The settings-file field is named `includeGeneralDefault` in version 6; the spec names the entity attribute only.
