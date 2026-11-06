---
type: report
description: "Telekin shows a pill below the menu bar with the battery ring on every Joy-Con connect and again when the level drops to 2 or 0."
created: 2026-11-06T11:41:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: c61378de1be209b657eb249291c604cd436cdd96
agent: claude/claude-sonnet-5-5
---

# Result

Telekin shows a pill below the menu bar (controller symbol, device name, "Connected" or "Battery Low", battery ring) on every Joy-Con connect and again when the level drops to 2 or 0.

- Tasks 39–43 in `tasks/todo.md` are done; `make test` passes (200 tests; new: `Tests/TelekinCoreTests/OverlayTests.swift`, five new cases in `ModeMachineTests.swift`), `make app` builds and signs.
- Core: `Event.batteryRead`, `Output.showConnectionOverlay`, `KnownDeviceType.batteryLevel` (reset on connect, never stored), `Config.batteryLowLevel` and `overlayDuration`. `ModeMachine` skips the first full report after a connect (`readsBattery`) and, in simple stick mode, holds full mode until one read (`batteryRead`, retried by `tick`), then goes back to simple.
- Shell: `JoyConHID` emits `.batteryRead` and requests full mode on every connect; `ConnectionOverlay.swift` is a click-through, non-activating panel at status-bar level (fade in, 4 s, fade out, a new one replaces the content).
- Verified: unit tests, build, and debug snapshots in light and dark (`overlay-connected-8/4`, `overlay-low-2/0`) look right. Not verified on hardware: nothing ran against a real Joy-Con. Untested on the device: the overlay position under the status items, the skip of the first full report, the simple-mode read after connect, the mode sequence in `build/app.log`.
- 👉 Bo: connect a Joy-Con in precise mode and in simple mode; the pill should appear within a second or two each time. The earlier report (`2026-11-04 1138 telekin build - battery log written.md`) covers the log, which is unchanged.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Connect in simple stick mode now requests full mode (0x30), not 0x3F, and the machine goes back to simple after the one read (spec rule BatteryReads). Two existing simple-mode `ModeMachine` tests now run after `batteryRead()`, since the full-report correction is suspended only while the read is pending.
- `KnownDeviceType.batteryLow` is a function `batteryLow(config:)`, not a property, so it follows the injected `Config` like the reducer does.
- The optional `menu_bar_icon` (status item shows the controller symbol while the overlay is up) is not built: smallest scope.
- Controller symbol is `gamecontroller.fill` (rendered in the snapshot); ring 32 pt, pill 290×64 pt, 12 pt from the right edge, 6 pt below the menu bar: the spec gives no sizes. The panel goes on `NSScreen.main`, falling back to the first screen.
- The accessibility label reads name and status, the value "Battery level n of 4" (five steps, no percent, as DD-19 says).
- The overlay is not shown for a read that arrives while the type is not connected (spec `requires`).
- The README's test count said 173 and was stale; it now says 200.
