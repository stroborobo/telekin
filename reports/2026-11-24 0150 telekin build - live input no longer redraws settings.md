---
type: report
description: "With Settings open, controller presses and stick moves no longer re-render the window; the recording sheet still follows live input. Version 1.4.3."
created: 2026-11-24T01:50:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 298ecedd30b2998f950180d2b20a3744dd45c741
agent: claude/claude-sonnet-5-5
---

# Result

With Settings open, controller presses and stick moves no longer re-render the window; the recording sheet still follows live input. Version 1.4.3, commit `9cb632e`. Follow-up to `reports/2026-11-24 0038 telekin build - hidden settings window does no work.md` (1.4.2).

- `make test`: 482 tests green (4 new), `make check` passes.
- **R9:** `viewsHear(of:_:)` (`TelekinCore/ViewChange.swift`) compares two `AppState`s with `held`, `taps`, `running` and the recogniser blanked; while a recording runs (before or after) the whole state is compared. `Store.state`'s `willSet` notifies the views only when it says true. Stick positions were never in the state.
- **R8 addition (icons):** `AppDirectory` no longer has a function property: it holds `icons: [String: NSImage]` and `fallback`, with a method `icon(_:)`. `AppCatalog.directory(of:)` (Edge) reads them for the running and the known apps on opening and on app launch/quit while Settings is open; `Store.directory` holds the value and the views read `store.directory` (the `directory` parameters of `SettingsView` and `DeviceDetail` are gone).
- **Tests:** `Tests/TelekinCoreTests/ViewChangeTests.swift` (live fields are not view state; connect count, battery, permission are); `Tests/TelekinTests/HiddenWindowTests.swift`: 200 alternating presses/releases (mapped button, unmapped, stick directions, ZR) leave `viewNotifications` unchanged with Settings open; a press during a recording notifies.
- **Not done / not verified:** the load probe with a virtual pad (OpenJoystickDriver) and the CPU numbers (1.6–1.9 % prototype in the spec) were not run here; the smoke item stays open. No Settings window was opened by hand, so "shows live input in the recording sheet" is covered by the Store test only, not seen.

# Spec proposals

None.

# Questions

## Tap badge in the smoke list
From: `Telekin - Architecture.md`, smoke list ("the recording sheet and the tap badge still follow live input").
No view reads `held` or `taps` (`withoutLiveInput` in `DevicePage.swift` already blanked them since 1.2.x; the badge's tooltip is static). R9 therefore changes nothing for a badge.
- [ ] A: drop "tap badge" from the smoke item
- [ ] B: it means something I didn't find; name it

# Worth checking

- `frontAppID` and `openAtLogin` stay view state (compared): rare changes, and the pages may read them.
- The icon directory is refreshed only while Settings is open; opening reads it fresh (the AppleScript-free `NSWorkspace` lookup runs once per opening).
- `viewsHear` blanks `recogniser` when no recording runs, so a recognised chain mid-press is not view state; with a recording it is compared.
