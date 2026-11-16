---
type: report
description: "Nothing changes for a user: Telekin 1.2.8 builds the Joy-Con's output reports, decides the dead zone, stick mode and stick position, and keeps the battery log, login item, permission check and first-start flag outside AppDelegate and JoyConHID."
created: 2026-11-16T16:20:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 8c56c1203728f91230f19ab745a3edf6805ee223
agent: claude/claude-sonnet-5-5
---

# Result

Nothing changes for a user: stage 6 (spec 1.2.8, the last refactoring stage) cuts the adapters down to their transport and leaves `AppDelegate` to wire; version 1.2.8.

State: `make test` 416 tests green (386 before, +30), `make check` passes with R7 (`shell` imports) active, `swift build -c release --product Telekin` and `make app` build. The debug `--snapshot` run writes the same 40 PNGs as 1.2.7, byte for byte (compared file by file with the 1.2.7 run). Commits: `c0f5048` (items 1–7), `73e8da8` (item 8, item 9, README, version).

Per item:

1. **Output reports in the Core.** `Sources/TelekinCore/JoyConOutput.swift`: `JoyConSubcommand` (`fullMode` 03 30, `simpleMode` 03 3F, `readCalibration(side)` 10 + address + 00 00 09, `homeLightOff` 38 01 00 00 11 11) and `JoyConOutput.report(_:)` (output report 0x01, packet counter 0–15 per Joy-Con, neutral rumble, subcommand), with the comments that say where the bytes are from (dekuNukem's protocol notes). `JoyConOutputTests` hold the literal bytes and a copy of the former adapter code as reference: every subcommand, both sides, 20 rounds so the counter wraps. `JoyConHID` keeps `IOHIDDeviceSetReport` and its log line.
2. **One battery log writer.** `JoyConHID` reports `(BatteryEntry, DeviceType)` through a new `onBattery` closure at the two places that logged before (a full report's battery state, a disconnect). `Sources/Telekin/Edge/BatteryLogFile.swift` is the one writer: same file, same `BatteryLog` lines, same time format, same failure handling (logged, never stops input). Test `theReportsOfASessionGiveTheLinesTheAdapterWroteBefore`: report bytes → `JoyConLayout.handle` → `BatteryLog` give the exact lines for a session, both sides, a session without readings.
3. **`lastModeRequest` removed.** Its helper `requestMode` went with it (it only set the field and called `send`).
4. **Decisions in the Core** (`AppliedSettings.swift`): `AppState.deadZonePercent(for:config:)` (own; default without settings; `recordingDeadZone` while a recording of that type runs; a larger own dead zone stays), `AppState.stickMode(for:)` (precise without settings), `AppState.stickRead(by:)` (owner type and the stick the input names; the Joy-Con key for a mapping without a stick input; nil for an unknown mapping). 13 tests in `AppliedSettingsTests`.
5. **Stick positions** are the Core value `StickPositions` (`record(DeviceEvent)`, `position(of:stickID:)`, `read(by:in:)`), a private property of `AppDelegate`, not part of `AppState`. Tests cover record/replace/rest/other events/same key on another type.
6. **System calls in the Edge.** `Edge/LoginItem.swift` (`SMAppService` register/unregister/status), `Edge/FirstStart.swift` (the `launchedBefore` flag), `Permission.watch` in `Edge/Permission.swift` (the 2 s Accessibility check). `AppDelegate` no longer imports ServiceManagement; it creates adapters and the store, connects events and outputs and shows the Settings window. The window code stayed in `AppDelegate` (moving it was optional; it is unchanged).
7. **Debug probes**: `DebugProbes.start(_:)` (in `UI/Snapshots.swift`, `#if DEBUG`); `AppDelegate` asks it once. The probes still never open the real settings file (the store stays lazy).
8. **Other adapters.** Moved to the Core with tests (`AdapterDecisionTests`, 9): the gamepad's type from GameController's product category (`DeviceType.gamepad(productCategory:)`, nil for a Joy-Con); the gamepad's battery report (`GamepadState.readBattery`: report a level once, clamp 0–100, remember the level as read); the cursor kept on a display (`keepOnADisplay`, `Rect`, half-open like `CGRect.contains`). What stays, and why: see *Worth checking*.
9. **Tests from the 1.2.7 review** added in `FlowTests`: the sidebar's add on a detected type asserts the new row and that the type is configured; `plusPressed` on a type with a running action gives `actionEnded` before `startRecordingTimeout`; the same row recorded and completed twice is followed both times.

## Edge lines that moved (from → to)

- `JoyConHID.swift` → `Edge/BatteryLogFile.swift`, unchanged: the `DateFormatter` ("yyyy-MM-dd HH:mm:ss"), the `BatteryLog` property, the log file URL, and the body of `logBattery` (now `record`, same `appendLine` call, same failure line).
- `AppDelegate.swift` → `Edge/LoginItem.swift`, unchanged: the `SMAppService.mainApp` register/unregister `do/catch` with its log line, and `SMAppService.mainApp.status == .enabled` (two uses: the output handler and the start).
- `AppDelegate.swift` → `Edge/FirstStart.swift`, unchanged: the two `UserDefaults.standard` lines (read, then set, in that order, before `Permission.granted()` is called).
- `AppDelegate.swift` → `Edge/Permission.swift` (`watch`): the `Timer(timeInterval: 2, repeats: true)` and `RunLoop.main.add(…, forMode: .common)`, with their comment.
- `AppDelegate.swift` → `UI/Snapshots.swift` (`DebugProbes`): the `Snapshots.directory`/`Task`/`OverlayProbe.demo` lines, same calls.
- `JoyConHID.swift` → Core: the bytes of the reports (the `report` array, the counter step, the subcommand arrays); not framework calls.
- `ActionOutput.swift` → Core: the three lines that tested the displays and clamped (`contains`, `first(where:)`, `min`/`max`).

## Edge lines that changed (with the reason)

- `JoyConHID`: `requestMode(0x30/0x3F, …)` (3 call sites) became `send(.fullMode/.simpleMode, to:what:)`, because item 3 removed `requestMode`; the `what` text and the bytes are the same. `requestCalibration` and `switchHomeLightOff` call `send` with a `JoyConSubcommand`. `send` takes the report from `device.output.report(subcommand)`; the `IOHIDDeviceSetReport` call (arguments, buffer, `CFIndex(report[0])`) and the log line are unchanged. `Device.packetCounter` and `lastModeRequest` became `Device.output`. `init` has the new `onBattery` parameter; `logBattery` calls became `onBattery(…)`.
- `Permission.watch`: the timer closure calls `Permission.granted()` and then `onCheck`; before, the closure first did `guard let self`. `AppDelegate` keeps the comparison, log line, `store.send` and `menu?.show` in its callback. The difference: `granted()` also runs if the delegate were gone, which it never is while the app runs.
- `GamepadInput`: `type(of:)` keeps `controller.extendedGamepad != nil` first and `controller.productCategory` second (same order), the `contains("Joy-Con")` test and the type construction are the Core function. `Pad.batteryLevel` is gone; `report(_:for:)` and the 3 s Bluetooth check use `pad.state` (`GamepadState.batteryLevel`).
- `ActionOutput.clampToDisplays`: `CGGetActiveDisplayList` (twice) and `CGDisplayBounds` stay in the same order; their result goes through `Rect`/`Point` to the Core and back to `CGPoint`.
- `AppDelegate`: closures for `deadZone`, `stickMode` and the action's stick read call the Core; `JoyConHID(…)` gets `onBattery`; the `store.perform` case for `.setLoginItem` calls `LoginItem`.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Not run: the normal app start (it would open Bo's real settings file; only the debug `--snapshot` run was used), no Joy-Con or gamepad attached, so the output bytes are checked against the former adapter code in the tests, not against a device. By hand (Bo's list): Open at Login toggles and stays; the permission banner goes away when the grant is given; the smoke list.
- Tests changed: one, `theSidebarsAddOnADetectedTypeIsStillOnlyAnAddMapping` asserts more (item 9). None deleted.
- Left in the adapters (item 8), with the reason:
  - `GamepadInput.labels(of:)`: the fallback names (`localizedName ?? key`, the d-pad direction names) are pure, but they sit between reads of `GCControllerButtonInput`; moving them means a raw intermediate type and rewritten edge lines.
  - `GamepadInput.disconnected`: sends a zero stick event for every stick with a vector; iterates a dictionary (order undefined), a small decision, left.
  - `GamepadInput`: the 3 s Bluetooth fallback (`batteryLevel == nil`, vendor name present) is a decision tied to a timer and `BluetoothBattery`'s lifetime; left. `Int((battery.batteryLevel * 100).rounded())` stays at the edge.
  - `KeyRecording.result(for:)`: the Esc check (`code != 53`) and "no key → cancelled" decide, but sit between framework calls (`NSEvent` characters); moving them would reorder edge calls (AD-9). `KeyRecorder` (UI, unchanged) repeats the same `keyCode == 53` test; a Core `KeyRecordingResult` could serve both in a later stage.
  - `ActionOutput.flags(_:)`, the mouse button/event type table, `key(_:)`: mappings from Core values to CoreGraphics constants, transport.
  - `BluetoothBattery`: matching by name, `Int(byte)`; nothing to move. `GameWatcher`: `isGameCategory` is already in the Core; `refresh` only compares with the last answer.
- Decisions I took where the spec was silent (open points): `JoyConSubcommand` is an enum with `bytes`; the counter is a `JoyConOutput` value held in `Device.output`. `StickPositions.record` takes a `DeviceEvent`. `deadZonePercent(for:config:)` defaults to `Config.standard` like the reducer. `BatteryLogFile` is created in `AppDelegate` and handed to `JoyConHID` as a closure. The Settings window stays in `AppDelegate`.
- `DebugProbes` lives in `UI/Snapshots.swift` (the only debug file) rather than a file of its own, to keep the file count down.
