---
type: report
description: "The pointer harness now activates the app, waits for a key window and looks for tracking areas in the whole view tree, and reports an invalid setup apart from drivers having no effect; written, not run."
created: 2026-11-24T21:10:51+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

`make probe-ui` got a setup phase and a setup check. Not run (Bo works at the Mac); `make test` (harness skipped) and `make check` green. Follow-up to `reports/2026-11-24 2029 telekin build - opt-in pointer harness prepared.md` and the concept session's first run (window not key, app not active, no tracking areas, all drivers no effect).

Changes in `Tests/TelekinTests/PointerHarnessTests.swift`:
- Activation: policy `.regular` (was `.accessory`) and `NSApp.finishLaunching()`, then up to 3 s of `activate(ignoringOtherApps:)` plus `makeKeyAndOrderFront` until the app is active and the window key, then 0.5 s settle. A polling wait, not a `didBecomeActive` observer: same effect, less code.
- Tracking areas: searched in the whole view tree (SwiftUI may keep them in a subview), printed as `tracking areas in the view tree: n [class:options…]`, so the first run's output shows where they live.
- Setup check before the sweep: app active, window key, window visible, at least one tracking area. If any fails the test prints `PROBE pointer: SETUP INVALID: <what>; sweep not run`, records an issue `SETUP INVALID: …` and stops. A valid setup with no driver reaching the rows still prints `NO EFFECT` and fails with "no in-process driver reached SwiftUI's hover tracking". The two failures are now told apart by their message.

# Spec proposals

None.

# Questions

None.

# Worth checking

Not verified without running it:
- Whether `.regular` plus `finishLaunching` makes a window key in a `swift test` process. If the line says `SETUP INVALID: app not active` again, the next option is running the harness as a small bundled .app (not built: a second executable and bundle would double the harness).
- Whether SwiftUI creates tracking areas before the first mouse event; if "no tracking areas anywhere" comes up with an active key window, a real event may be needed to create them, and the check would need to move after the first move.
- While `.regular` is set, a Dock icon appears for the test process during the run (opt-in only).
