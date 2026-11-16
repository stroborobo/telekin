---
type: report
description: "Nothing changes for users; internally there is now one device event and one stick reader, version 1.2.4."
created: 2026-11-16T15:10:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 536f423fcec719d77a386ee935439b80d69a991f
agent: claude/claude-sonnet-5-5
---

# Result

Nothing changes for users (version 1.2.4): Joy-Con and gamepads now share one `DeviceEvent` and one stick reader, with no behaviour difference found.

Earlier report: `reports/2026-11-16 1447 telekin build - tests first, reports and outputs as values.md` (stage 1, 302 tests).

Commits:
- `8a1ba9b` test(core): stage 1 tests assert concrete values, order and boundaries (step 1, tests only).
- `be969e3` refactor(core): one DeviceEvent and one stick reader, version 1.2.4 (steps 2 to 4, README, Info.plist).

Checks:
- `make test`: 315 tests pass. Before: 302. After step 1: 312 (+10). After steps 2 to 4: 315 (+3, `DeviceEventTests`). No test deleted.
- `make check`: all active rules hold (R5 stays inactive).
- `swift build -c release --product Telekin` and `make app` build.
- Starts: a debug `--snapshot <dir>` run (scratchpad) exits 0 and writes its 40 files. The normal app start was not run: it reads and writes Bo's real settings file, which `CLAUDE.md` forbids for probes. A real start, and a test with a controller, are open for Bo.

What is where:
- `Sources/TelekinCore/DeviceEvent.swift`: `DeviceEvent` (connected, disconnected, pressed, released, `stick(type, id:, vector)`, batteryRead), `joyConStickID` (`""`, internal; the settings file still writes `stickID` only for gamepad inputs) and `reducerEvent`.
- `Sources/TelekinCore/StickReader.swift`: `StickReading.read(x:y:deadZonePercent:held:)`: dead zone, release band, direction hysteresis, vector scaling. `JoyConLayout.decode` and `readGamepad` both use it. `GamepadStick` and the Joy-Con's own copy (`releaseBand`, `switchRatio`, `direction()`) are gone.
- `JoyConReportEvent` and `GamepadReportEvent` are gone; `JoyConLayout.handle` and `readGamepad(_:type:state:deadZonePercent:)` return `[DeviceEvent]`.
- README follows (layout bullets, status, spec list).

## Edge lines changed (all only pass an event on)

- `Sources/Telekin/Edge/JoyConHID.swift`: nested `enum Event` removed; `onEvent` property and `init` parameter typed `(DeviceEvent) -> Void`; the four-case `switch` over `result.events` replaced by `result.events.forEach(onEvent)`.
- `Sources/Telekin/Edge/GamepadInput.swift`: `onEvent` property and `init` parameter typed `(DeviceEvent) -> Void`; disconnect sends `.stick(pad.type, id: id, .zero)` instead of `.stickOf(pad.type, id, .zero)`; the `readGamepad` call gains `type: pad.type`; the three-case `switch` replaced by `events.forEach(onEvent)`.
- `Sources/Telekin/AppDelegate.swift`: `handle` takes `DeviceEvent` (a `stick` fills `sticks`, everything else goes through `reducerEvent` to `store.send`); one `deadZone` closure (with the recording dead zone) passed to `JoyConHID` and `GamepadInput` instead of two copies; stick key fallback `?? DeviceEvent.joyConStickID` instead of `?? ""`.

No callback, context pointer, run loop mode, timer, send or CGEvent line changed. Order of events within a report is unchanged.

## Tests changed

- Step 1 (`8a1ba9b`): `ActionEventTests`, `GamepadReportTests`, `JoyConReportTests` assert more: exact tap keys and flags, mouse tap, left before right drag, click count reset, double-click distance and interval boundaries, scroll remainder across ticks, exact events and order for dead zone, stick across, two buttons, circle direction goldens, battery event place (no longer dropped).
- Steps 2 to 4: `JoyConReportTests`, `GamepadReportTests`, `GamepadTests` changed only because the types merged (`JoyConReportEvent`/`GamepadReportEvent` to `DeviceEvent`, `GamepadStick.read` to `StickReading.read`; Joy-Con tests now name a device type). New: `DeviceEventTests` (reducer event mapping, Joy-Con stick id, Joy-Con and gamepad read a stick the same on a grid).

# Spec proposals

None.

# Questions

None.

# Worth checking

- Equivalence assumption: the Joy-Con's "was pressed" (previous pressed set contains the free stick) is treated as the gamepad's `held != nil`; the grid test in `DeviceEventTests` covers it, no difference found.
- A Joy-Con stick event now carries `joyConStickID` (`""`), the key `AppDelegate` already used for its single stick, so the lookup is the same as before.
- Not verified on hardware: no Joy-Con or gamepad was connected in this run.
- Decided myself (Decision rules, smallest scope): the stick reader's release band and switch ratio stay derived from `Config.standard`; `GamepadTests` test titles still contain "GamepadStick" (names only, renaming would touch tests for no gain).
