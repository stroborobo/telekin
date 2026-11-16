---
type: report
description: "A gamepad that disconnects with a modifier just pressed no longer fires that modifier's tap; the stick hysteresis and recording threshold are now named in Config, as the spec states them."
created: 2026-11-16T14:10:15+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: a04a821f88985e84f7dfc0661c33318719310451
agent: claude/claude-sonnet-5-5
---

# Result

A disconnect now drops what is held and releases nothing, on gamepads too (version 1.2.2).

- Snapshot 1.2.2 was read as a diff against 1.2.1. Four changes; three were already built:
  - **Disconnect releases nothing (rule DeviceDisconnects):** the reducer already cleared `held` and `taps` without firing a tap, and the Joy-Con path sends no releases. Only the gamepad shell did: `GamepadInput.disconnected` turned every pressed input into a release before the disconnect, so a modifier pressed under `tap_duration` earlier would fire its tap. That loop is removed ([GamepadInput.swift](Sources/Telekin/GamepadInput.swift)). The zero stick vectors it also sent stay: they are no input release.
  - **Stick hysteresis (InputPressedAsTrigger):** already built (5 points release band, 25 % switch ratio) as constants in `JoyConLayout`. They are now `Config.stickReleaseBandPercent` and `Config.stickSwitchPercent`, and `JoyConLayout` derives its values from them, so the spec's config block and the code have one source.
  - **Recording threshold (InputRecordingCompletes):** already built (`Config.recordingStickPercent` 50, `recordingDeadZone`, used for Joy-Cons and gamepads). Only a test of the defaults is new.
  - **Battery log wording:** the behaviour (first full report after a connect and after an app start is logged, shared per device type) was already as now stated.
- Tests (254 green, 2 new): a disconnect right after a modifier press fires nothing and leaves no held input or tap; the config defaults. The disconnect test was green at once, because the reducer already behaved that way; the gamepad fix is in the shell and has no test.
- Version 1.2.2 in `Info.plist` and README (spec commit recorded there).
- Not verified: a real gamepad disconnect (no gamepad at hand; gamepad support has never run on a device). `swift build` succeeds; the app was not launched.
- Plan: no `/plan` files written; the delta was small and `tasks/` is unchanged.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The gamepad zero stick vectors on disconnect are kept (they only stop continuous actions, which `endRunning` ends anyway), since the spec speaks only of inputs turned into releases.
- Config constants are `Config.standard` values read by static properties of `JoyConLayout`, not injected: the decoder has no config parameter and the spec's values are not user settings.
