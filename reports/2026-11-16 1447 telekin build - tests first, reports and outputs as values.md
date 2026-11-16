---
type: report
description: "Nothing changes for a user (version 1.2.3): the adapters' pure logic now sits in the Core with 48 new tests, files are sorted into Edge and UI, and make check enforces the architecture rules."
created: 2026-11-16T14:47:32+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 71b1729ebd63eb377189a98dd046b29cd703cf00
agent: claude/claude-sonnet-5-5
---

# Result

Refactoring stage 1 is done (version 1.2.3, no behaviour change): a Core test can now go from the bytes of a Joy-Con report, a gamepad sample or an `Output` to the events the reducer gets and the key, mouse and scroll events Telekin would post. Tests: 254 before, 302 after, all green; `make check` passes.

- **`make check`** ([tools/check.swift](tools/check.swift), Makefile target): reads `spec/files/Telekin - Architecture.json`; checks the module of every file (longest path), missing folders, `imports`, `forbidden`, `active: false` printed as inactive, unknown keys fail. Output names file, line and rule; exit 1 on a finding. Tried by hand against a bad import in the Core, `nonisolated(unsafe)` in the Core and a stray file under `Sources/` (all failed as they should); the unknown-key path is not tried, as `spec/` is not edited.
- **Moves** (`git mv`, content unchanged, own commit): into `Sources/Telekin/Edge`: `ActionOutput`, `BluetoothBattery`, `GameWatcher`, `GamepadInput`, `JoyConHID`, `KeyRecording`, `KeyboardLayout`, `Permission`. Into `Sources/Telekin/UI`: `Chip`, `ConnectionOverlay`, `ControllerSettings`, `DevicePage`, `GeneralPage`, `InputRecordingSheet`, `KeyMenu`, `KeyRecorder`, `LayerList`, `MappingRowView`, `Menus`, `PermissionBanner`, `Previews`, `SettingsView`, `Snapshots`, `StatusMenu`. Stay: `AppDelegate`, `Store`, `Log`, `main.swift`. Mixed files: `GeneralPage` (calls ServiceManagement) and `KeyRecorder` (starts the event tap through `KeyRecording`) are in UI, as the architecture document's *Open* says; `ConnectionOverlay` (an `NSPanel` plus its SwiftUI view) and `StatusMenu` (the menu bar item) are in UI; `AppDelegate` also imports ServiceManagement and stays as the composition root.
- **Joy-Con** ([JoyConReports.swift](Sources/TelekinCore/JoyConReports.swift)): `JoyConLayout.handle(report:state:deadZonePercent:now:)` takes the report and a `JoyConDeviceState` (pressed, stick, mode machine, last report ID, calibration and its requests) and returns the next state and a `JoyConReportResult` (events, mode commands, battery reading for the log, calibration request, log lines). The logic of `received` and `publish` is moved as it was. `JoyConHID` keeps manager, callbacks, sending, timers and the battery log file.
- **Gamepad** ([GamepadReports.swift](Sources/TelekinCore/GamepadReports.swift)): `readGamepad(_:state:deadZonePercent:)` takes a `GamepadSnapshot` (all buttons and both sticks' axes) in place of `GCExtendedGamepad`.
- **Output** ([ActionEvents.swift](Sources/TelekinCore/ActionEvents.swift)): `ActionEventState.perform(_:env:)` turns an `Output` into `SystemEvent` values (key events with flags and order, `keyNotTypable`, mouse button with click count and position, pointer step with moved/dragged mode, scroll, Mission Control); `tick(seconds:stick:)` does the stream step with the carried remainder. `ActionOutput` turns each value into a `CGEvent`; the 60 Hz timer, the pointer position, the displays and Mission Control's launch stay there.
- **Tests** (48 new, none deleted or changed): [JoyConReportTests](Tests/TelekinCoreTests/JoyConReportTests.swift) (every button of both Joy-Cons in full and simple mode, hat, stick through a full circle and across the dead zone and back, connect with battery read through the reducer to the overlay output, calibration, report-mode logs, game hold), [GamepadReportTests](Tests/TelekinCoreTests/GamepadReportTests.swift) (every button and trigger, both sticks, circle, dead zone, through the reducer), [ActionEventTests](Tests/TelekinCoreTests/ActionEventTests.swift) (key combo down and up, tap, character lookup, click, double click and the count rules, drag, mouse and scroll stream). One test in `TriggerTests` for the spec 1.2.3 wording of DeviceDisconnects: while a second device of the type stays, held inputs stay and nothing is released. The reducer already behaved so.
- **README** names the folders, `make check`, the new Core functions, version and test count. Version 1.2.3 in `Info.plist`.
- **Edge lines changed** (AD-9; all in files named here, none in a callback registration, run loop mode, context pointer or timer): `ActionOutput.key` (the loop over a stroke's events moved to the Core; the `CGEvent` lines are the same, the failure log now names the key code instead of the combo's label); `ActionOutput.mouse` (button and event type now come from `MouseButton`; position and click count are passed in instead of computed there); `ActionOutput.move` (event type and button come from `PointerMode`, `CGPoint` conversions); `ActionOutput.scroll` (wheel values passed in); `ActionOutput.cursor` (returns the Core's `Point`); `ActionOutput.startTimer` (the timer lines are the same, the remainder reset calls the state). `GamepadInput.update`: the lines that read `GCExtendedGamepad` now fill a `GamepadSnapshot`; a missing optional button gives `false`, which the old `add` also did. `JoyConHID`: the lines that send (`requestMode`, `send`, calibration, Home LED), the callbacks, the removal and the timers are unchanged; only `received` and `publish` were replaced by the Core call, and `requestCalibration` no longer counts requests (the state does).
- **Could not move unchanged:** (1) in `received` the mode commands and the calibration request now go before the events of the same report, where the `batteryRead` event used to come before a command: the events reach the store a little later than the sends, no effect expected. (2) `JoyConHID` now asks for the dead zone on every report, not only on full ones; it only reads a closure. (3) If one key event of a stroke cannot be created, the later ones are still tried (before, the loop stopped); that failure is only logged and has never been seen. (4) `ActionOutput.mouseSpeed` and `scrollSpeed` moved with the stream code to `ActionEventState` (same values, nothing else used them).
- **Checked:** `make test`, `make check`, `swift build -c release --product Telekin` and `make app` (built and signed) pass. Started: the debug build with `--snapshot <dir>` ran, exit 0, 40 PNGs of the views. **Not run:** the normal start of the app, because it opens Bo's real settings file (CLAUDE.md); no controller was tried. The smoke list of the architecture document applies to the changed edge lines above: a button sends its key, the stick moves the pointer, a click and a double click, scroll, a gamepad button.
- `/plan` files: none written; `tasks/` is unchanged (the stage's six items were the plan).

# Spec proposals

None.

# Questions

None.

# Worth checking

- Two Core event types, `JoyConReportEvent` and `GamepadReportEvent`, plus `SystemEvent`: the Limits forbid one event type for both adapters in this stage, so the duplicated `pressed`/`released` cases stay until the stage that merges them. The tests map them to reducer events by hand; the shell still goes through `JoyConHID.Event` and `AppDelegate.handle`.
- `Point` and `MouseButton` are Core types instead of `CGPoint` and `CGMouseButton`, because the Core may import Foundation only (rule R1).
- `StatusMenu` is in UI (a menu bar item is a view of the app); the architecture document lists "views" for UI, not this file by name.
- `JoyConDeviceState` keeps the `ModeMachine`, so the shell's idle tick, game change and stick mode change work on `device.state.machine`.
- `GamepadReportTests` has one `nonisolated(unsafe)` (a table of key paths); rule R2 applies to the Core folder only.
- Every full report after the first one carries a battery read; the reducer takes it only when the level changed. The new tests leave those events out unless they test the battery.
