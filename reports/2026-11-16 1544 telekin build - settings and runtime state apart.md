---
type: report
description: "Nothing changes for users; internally a device type is two values, settings (what the file stores) and runtime state, and one Core function says which mappings apply (version 1.2.6)."
created: 2026-11-16T15:44:33+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: dbc600b1d2a4536c7b561c0ab5e3364023782cb9
agent: claude/claude-sonnet-5-5
---

# Result

Nothing changes for a user of 1.2.5 (version 1.2.6), apart from one small difference listed under *Questions*: stage 4 is done. A device type is two values (`DeviceSettings`, `DeviceRuntime`), the settings are saved, loaded and compared as a whole, one Core function says which mappings apply now, and views take the part they show.

Earlier report: `reports/2026-11-16 1525 telekin build - inputs as values, labels as state.md` (stage 3, 344 tests).

Commit: `da1512d` refactor(core): settings and runtime state apart, version 1.2.6 (code, tests, README, Info.plist in one change).

Checks:
- `make test`: 357 tests pass. Before: 344. No test deleted; 13 new tests (`SettingsRuntimeTests`).
- `make check`: all active rules hold.
- `swift build -c release --product Telekin`, `make app` and the debug build succeed.
- Starts: the debug `--snapshot <dir>` run exits 0 and writes its 40 images; all 40 are byte-identical to the images the same run wrote for 1.2.5. The normal app start was not run: it reads and writes Bo's real settings file, which `CLAUDE.md` forbids for probes.
- The settings file format is unchanged: the stage 3 byte-for-byte tests (`InputFileTests`, the 1.2.4 fixtures) pass without a change to what they expect.
- Not checked by me (the spec reserves it for Bo): the real settings file after the update, changing a dead zone and a stick mode, removing a device type, a modifier firing, recording an input, the list not redrawing on input.

What is where:
- `Sources/TelekinCore/Model.swift`: `DeviceSettings` (device type, dead zone, stick mode, mappings; `Codable` itself with the same keys, `stickMode` optional on reading; `layers`, `duplicates`, `status` are its questions), `DeviceRuntime` (connections, battery level, labels, held inputs, tap candidates; `label(of:)`, `inputMenu`, `chainDescription`), `KnownDeviceType` = `settings: DeviceSettings?` + `runtime` (nil settings = only detected), `AppState.settings` (all configured types' settings, in list order), `AppState(settings:)`, `AppState.known(_:)`.
- The one function: `AppState.activeMappings(of:)`. The reducer (inputs pressed and released, taps, `MappingStopsBeingActive`), `modifierInputs(of:)` and `heldModifiers(of:)` ask it; `KnownDeviceType.activeMappings`, `modifierInputs` and `heldModifiers` are gone. `tapOnly` and `chainsUsingAsModifier` are now questions put to its result (`Layers.swift`).
- `SettingsFile`: `save(_ settings: [DeviceSettings])`, `Loaded.devices: [DeviceSettings]`; the dead-zone cap is applied to the loaded value. `AppState.persistentDevices` and the field-by-field copy in `load` are gone; the Store saves when `next.settings != state.settings`.
- Views: `Chip`, `LayerTitle`, `InputMenuItems`, `InputRecordingSheet` take a `DeviceRuntime`; `ControllerSettings` takes a `DeviceSettings` and whether it can be edited; `LayerList` and `MappingRowView` take settings, runtime (`withoutLiveInput`, now on `DeviceRuntime`, still strips held inputs and tap candidates so rows do not redraw on input) and the active mappings, which `DeviceDetail` asks from the state. No view that did not redraw on input starts to. Stick positions stay in `AppDelegate.sticks`.
- README follows (layout bullet, version, test count, spec list; the earlier bullets now name `DeviceSettings` and `DeviceRuntime`).

## Edge lines changed

No file in `Sources/Telekin/Edge/` changed. Outside the edge, three lines in `AppDelegate.swift` read the dead zone and stick mode from the settings value: `store.known(type)?.deadZonePercent` became `store.known(type)?.settings?.deadZonePercent` (line 49), `...?.stickMode` became `...?.settings?.stickMode` (lines 52 and 62, the second with `?? .precise` kept for types without settings). Same values as before.

## Tests changed

Only because a type they name changed, or to assert more; none deleted:
- `EditTests`, `TriggerTests`, `OverlayTests`, `InputRecordingTests`, `JoyConReportTests`, `GamepadReportTests`, `GamepadTests`, `LayersTests`, `MappingStatusTests`, `InitialSelectionTests`: fields moved (`devices[0].runtime.held`, `.runtime.connectedCount`, `.runtime.batteryLevel`, `.settings?.deadZonePercent`, `.settings?.stickMode`), `KnownDeviceType(deviceType:deadZonePercent:)` became `KnownDeviceType(settings:)`, `(detected:)` or `DeviceSettings(...)`, `status`, `duplicates` and `layers` are asked of `DeviceSettings`, `tapOnly` and `chainsUsingAsModifier` of the active rows, labels and `chainDescription` of `DeviceRuntime`.
- Asserting more: `theDeadZoneOfAnUnconfiguredTypeCantBeSet` and `theStickModeCanBeSetOnConfiguredTypesOnly` now also assert the state is unchanged and the detected type has no settings (the defaults they used to read from a field now come from `shownSettings`); `lowMeansTheLowPercentOrBelowAndNothingIsStored` asserts the settings value is the same after battery levels were set (it asserted a copy's `batteryLevel` is nil); `configuredDevicesSurviveARoundTripDetectedOnesDont` asserts the loaded runtime is the empty runtime.
- `StorageTests`, `InputFileTests`, `GamepadTests`, `InputMenuTests`: `file.save(...)` takes `[DeviceSettings]`; `InputMenuTests` builds a `DeviceRuntime` where it only needs labels and a `KnownDeviceType` where it runs the reducer; the loaded-file comparison in the gamepad round trip is now the whole settings value.
- New (`SettingsRuntimeTests`, 13): a runtime change (connect, second connect, disconnect, press, release, battery read, labels, disconnect with a held input, starting and cancelling an input recording) leaves the settings value equal; a runtime change changes the runtime and not that type's settings; each setting change (dead zone, stick mode, add, remove, disable, chain, action, remove device type) changes it and a setting change leaves the runtime alone; a detected type has runtime and no settings, and its first mapping makes it configured with the defaults; the settings value lists configured types in list order; removing a connected type drops its settings and keeps its runtime; `activeMappings(of:)` for enabled, disabled, incomplete, blank, invalid and free-stick-trigger rows, per type, for an unknown and for a detected type, and when a row stops applying; `modifierInputs(of:)` and `heldModifiers(of:)`; disabling a started row ends its action; `tapOnly` and `chainsUsingAsModifier` read the active rows only.

# Spec proposals

## Order of the modifiers in the settings file
- Where: `Telekin - Refactoring.md`, stage 3 item 2 and this stage's "same bytes" limit.
- Proposal: say that a mapping with two or more modifiers is out of the byte-for-byte promise, or ask for the modifiers to be written sorted.
- Reason: `Mapping.modifiers` is a `Set` and its JSON array follows the set's iteration order, which changes from run to run. That was so in 1.2.4 and 1.2.5 too and I left it. The byte-for-byte tests use files with at most one modifier per mapping.

# Questions

## Dead zone and stick mode of a removed type that is still connected
From: `Telekin - Refactoring.md`, stage 4 item 1 ("a type that is only detected has runtime and no stored settings") against "nothing changes for a user".
In 1.2.5 "Remove Device…" on a connected type deleted its mappings but kept its dead zone and stick mode in memory until the next start; adding a mapping again (the "+" of the detected entry) brought them back. With settings as a value, a type that is only detected has none, so after removing it the dead zone and the stick mode are the defaults at once, and a new mapping starts from the defaults. Nothing is lost on disk (the file did not store them for a removed type either). Wanted differences in the spec do not list it, so I did not build the old behaviour around it.
- [ ] A: accept it (the removed type starts again from the defaults, as after a restart)
- [ ] B: keep the old behaviour: the spec says where the last dead zone and stick mode of a removed, connected type are kept (e.g. runtime state), and I add it

# Worth checking

- `KnownDeviceType` stays as a pair (`settings?`, `runtime`) in one ordered list, not two dictionaries or two lists: the sidebar and the file keep the order of the list (a type configured later than another is discovered earlier or later), and a view or a test that holds one entry has both parts. `AppState.settings` is derived from the list, so nothing is copied field by field any more.
- `addMapping` on a detected type creates the settings with `Config.defaultDeadZonePercent` and precise sticks; before, the entry already held those values.
- `DeviceDetail` still takes the whole `KnownDeviceType` (it shows the title, the connection state, the empty page and the stick block, and passes down the parts); it redrew on input before and still does. The rows below it get settings, the runtime without held inputs and the active mappings, all equal when only an input changes.
- `withoutLiveInput` (the AD-7 workaround) stays, now on `DeviceRuntime`: removing it would make every row redraw on every press again.
- The `MappingStopsBeingActive` loop now asks `activeMappings(of:)` for the type of each row; the rows it checks are those of the state before the event, as before.
- The Settings page's row status and duplicates stay questions of the settings, as the spec says; `tapOnly` and the "is a modifier in ..." hint ask the active mappings, so a disabled or invalid row never makes another row tap-only (same as before).
- Wanted differences: the spec lists none; the one found is under *Questions*.
