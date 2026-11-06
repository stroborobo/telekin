---
type: report
description: "The app now reports version 1.1.0, a replacement battery overlay no longer vanishes during the previous one's fade-out, and the return to simple mode is sent once."
created: 2026-11-06T11:44:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: c61378de1be209b657eb249291c604cd436cdd96
agent: claude/claude-sonnet-5-5
---

# Result

The app reports version 1.1.0, a replacement battery overlay no longer vanishes during the previous one's fade-out, and the return to simple mode is sent once.

Follow-up run to `2026-11-06 1141 telekin build - battery overlay on connect and when low.md`, after the review. `make test` passes (202 tests), `make app` builds and signs; the bundle shows `CFBundleShortVersionString` 1.1.0, build number 156 (commit count, as before).

1. Version: `Info.plist` `CFBundleShortVersionString` 1.0 → 1.1.0 (spec `-- version: 1.1.0`, Spec defaults "The spec sets the version"); README status line says 1.1.0.
2. Overlay race (`ConnectionOverlay.swift`): `show()` during the fade-out left the old completion seeing a non-cancelled item and hiding the new overlay. Now the close and fade-out hold a ticket from `OverlayLifecycle` (`Sources/TelekinCore/OverlayLifecycle.swift`); only the latest `show()` is current, so an old timer or fade does nothing, before or during the fade. Test: `OverlayLifecycleTests.swift`. The panel and animation are not tested (UI); the ticket rule is.
3. Double request: `ModeMachine.batteryRead(now:)` now sets `lastRequest`, so a `receivedFull` in the same report handler adds no second `requestSimple`. Test: `theReturnToSimpleModeIsSentOnceEvenWhenAFullReportFollowsInTheSameHandler`; the other `batteryRead` calls in `ModeMachineTests.swift` pass `now`.

Not verified on hardware: no Joy-Con was connected; the overlay replacement was not watched on screen.

# Spec proposals

None.

# Questions

None.

# Worth checking

- `batteryRead` got a `now` parameter (the review asked for the request to be recorded; the machine has no clock of its own).
- Tickets as a core struct, not only a shell counter, so the rule has a test; the shell holds one `OverlayLifecycle` value.
