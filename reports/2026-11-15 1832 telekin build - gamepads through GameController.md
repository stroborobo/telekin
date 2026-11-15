---
type: report
description: "Extended gamepads (Xbox Elite 2 first) work next to the Joy-Cons: buttons, both sticks, labels from the device, battery in percent; written without a gamepad, so untested on a device."
created: 2026-11-15T18:32:01+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: dbe3c3aa1a31ca5192170039a1eadf344e3710b4
agent: claude/claude-sonnet-5-5
---

# Result

Spec 1.2.0 is built (version 1.2.0). **No gamepad was at hand: everything that talks to GameController or Bluetooth is untested on a device.** The pure parts have tests (237 green, 14 new); `make app` builds and the bundle shows 1.2.0.

- Core: `DeviceType.family`, `Input.stickID`, the gamepad input list in display order (`Gamepad.swift`, `inputs(of:)`), duplicates compared per stick, `SetStickMode` ignored for gamepads, `GamepadStick` (Joy-Con precise rules per stick), `DeviceLabels` for device-given names and symbols. Older settings files load unchanged; family and stick id are written only for gamepads.
- Battery in percent: `Config.batteryLowPercent = 25`, overlay rule (once on crossing 25, once at 0), Joy-Con levels read ×12.5 at the HID edge (`BatteryLog` keeps raw levels), ring fill `level/100`.
- Shell: `GamepadInput.swift` (GameController, background events, Joy-Cons skipped, battery poll on the 10 s tick), `BluetoothBattery.swift` (Battery Service fallback, created 3 s after a connect only if GameController gave no battery), per-stick vectors for continuous actions, Settings without the stick mode row for gamepads, input menu with two stick sections and the D-pad among the buttons, chips with the device's SF Symbols, `NSBluetoothAlwaysUsageDescription` in `Info.plist`.

# Spec proposals

None.

# Questions

## Does GameController need Input Monitoring inside Telekin?
From: spec DeviceConnects and PermissionChanges guidance (unverified). Not checkable here. If gamepad input stays silent while another app is in front, that is the first suspect.
- [ ] A: Bo tries the Elite 2 and reports
- [ ] B: add a log line per controller event to see what arrives

## Is the name match for the Bluetooth battery good enough?
From: spec BatteryReads guidance (peripheral matched by name to vendorName, a better match is open). Two gamepads with the same name would share one reading.
- [ ] A: keep the name match (one gamepad of a kind at a time)
- [ ] B: find a stronger match with a device in hand

# Worth checking

- The element keys ("Button A", "Direction Pad Up", "Left Thumbstick Button", "Button Options", "Button Home") are written from the spec's examples and GameController's naming; if one differs on the device, its mapping would not fire. The labels registry registers the device's own keys at connect, so a mismatch shows in the menu text.
- Labels exist only after a gamepad connected in this run; before that chips show the key (decided: nothing is stored).
- GameController's battery is polled every 10 s (open in the spec); a change shows within that time.
- A gamepad's triggers count as pressed by GameController's own threshold (spec), as buttons.
- Overlay icon for a gamepad is the existing controller symbol (spec asks for no gamepad picture).
- Probes are not part of this run (no device); `probe/` unchanged.
