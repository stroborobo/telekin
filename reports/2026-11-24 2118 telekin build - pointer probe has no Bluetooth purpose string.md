---
type: report
description: "The probe bundle no longer carries the Bluetooth usage string, so a Bluetooth access ends it loudly instead of showing a permission prompt; no Bluetooth user was found in the probe path; written, not run."
created: 2026-11-24T21:18:48+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

`make probe-ui` now removes `NSBluetoothAlwaysUsageDescription` from the probe bundle's `Info.plist` (`plutil -remove`, checked on a copy: key gone), and on a missing `RESULT PASS` prints a hint to look at `~/Library/Logs/DiagnosticReports/`. `make test` and `make check` green; probe not run. Follow-up to `reports/2026-11-24 2117 telekin build - pointer probe runs on the app's own run loop.md`, after Bo saw "TelekinProbe wants to use Bluetooth" in front of the probe.

Effect (macOS behaviour, not tested here): an app that touches Bluetooth without a purpose string is ended by the system with a crash report that names the caller, so a missed access fails loudly and no prompt can block activation. The ad-hoc signature changes per build, so a granted or denied answer would not carry over; avoiding the access is the stable way.

Search for the trigger by reading (nothing found, untested): in `--pointer-probe` mode `applicationDidFinishLaunching` returns before the normal start, so these are never created: `JoyConHID` (IOHIDManager), `GamepadInput` (GameController, `shouldMonitorBackgroundEvents`, `genericLabels`), `BluetoothBattery` (the only CoreBluetooth user, created only when a pad without a GameController battery connects), `GameWatcher`, `FrontApp`, the real store. The probe builds only a previewing Store (temp-directory files) and `SettingsView` on sample data; no UI file imports GameController, IOKit or CoreBluetooth (grep). So the likely sources are the framework loads of the debug binary (GameController is linked) or something the sample views touch indirectly; the crash report from the next run will name it.

The run-loop change of the previous run stays (small, already committed).

# Spec proposals

None.

# Questions

None.

# Worth checking

- Untested: that the prompt came from this and that removing the key stops it; if the next run crashes, the `.ips` file shows the stack (probably GameController or CoreBluetooth) and tells where to cut.
- The shipped app's `Info.plist` is unchanged; only the copy in the probe bundle loses the key.
