---
type: report
description: "The pointer probe now sets the regular activation policy at start and runs as async steps on the app's own run loop, with more diagnostics in its first line; written, not run."
created: 2026-11-24T21:17:44+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Two changes, `make test` and `make check` green, probe not run. Follow-up to `reports/2026-11-24 2114 telekin build - pointer probe pumps the event queue.md`, after three bundled runs that all ended `app active false, window key false`, even with external `activate` requests.

1. Likely cause, found by reading (inferred, untested): `Sources/Telekin/main.swift` called `setActivationPolicy(.accessory)` for every start, whatever the bundle's `LSUIElement`, and the probe switched to `.regular` only later inside its run. An accessory app does not become active the normal way, and the late switch did not take (or not in time). Now `main.swift` sets `.regular` when `--pointer-probe` is among the arguments, before `app.run()`; every other start still gets `.accessory` (one changed line in shipped code, noted below).
2. No nested loops any more (`Sources/Telekin/UI/PointerProbe.swift`): `run`, `measure` and the waits are async; each pause is `Task.sleep`, so the app's own run loop keeps running between steps. Activation wait: every 0.1 s `NSApp.activate()`, `NSRunningApplication.current.activate(options: [.activateAllWindows])` and `makeKeyAndOrderFront`, up to 3 s. The `nextEvent` pump of the previous run is gone (not needed on the real loop).
3. The first `PROBE pointer:` line now also prints `NSApp.isRunning`, `NSRunningApplication.current.isActive` and the activation policy (0 = regular), so a failed setup says which part is missing.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Untested: that the app becomes active and key now. If it still does not, the three new values in the first line separate "not running", "system says not active" and "wrong policy".
- Shipped-code change: `main.swift` reads the launch arguments for the policy. Without the argument nothing differs, and the release build keeps the argument harmless (the probe itself is DEBUG only, so `--pointer-probe` in a release build would only make a regular app with a Dock icon).
- CPU per driver is now measured over a sweep that includes the sleep gaps (main-thread CPU time only, so sleeping costs nothing); idle control is measured the same way.
