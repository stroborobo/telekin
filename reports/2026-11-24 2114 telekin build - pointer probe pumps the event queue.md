---
type: report
description: "The pointer probe now pumps AppKit's event queue instead of only the run loop, the likely reason activation, key window and posted mouse moves never arrived; written, not run."
created: 2026-11-24T21:14:06+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

One change in `Sources/Telekin/UI/PointerProbe.swift`: `settle` pumps `NSApp.nextEvent` and `sendEvent` until its deadline, not `RunLoop.run(until:)`. `make test` and `make check` green; probe not run. Follow-up to `reports/2026-11-24 2113 telekin build - pointer probe as a bundled app.md`; it answers the addendum that arrived after that run (frontmost "SwiftPM test" app, yet `app active false, window key false`).

Cause found by reading, not by running (inferred): the old harness only ran the run loop. In AppKit, activation, key-window changes and every event posted with `NSApp.postEvent` or `CGEventPostToPid` reach the app through `nextEvent`/`sendEvent`, which `RunLoop.run(until:)` never calls. In a `swift test` process nobody pumps them, so the process was frontmost to the system (that is what Bo saw) while `NSApp.isActive` and `isKeyWindow` never updated, and two of the three drivers could not deliver anything. It was not read too early (the wait was 3 s), and the thread and process were the same (one process, main thread; the helper is the test host itself).

The bundled-app version stays, and needed the same fix: its sweep runs inside a block of the main queue, where the outer run loop cannot deliver events either, so nested `RunLoop.run` would have failed the same way. The smaller option the addendum prefers (fix the test harness) is gone since that harness was deleted in the previous run; with the pump the old one would likely have worked too, which is untested.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Untested: that the pump alone makes the app active and key, and that it lets the three drivers reach the rows.
- `nextEvent(until:)` returns nil at the deadline, so each settle lasts its full time even with no events (as before).
- If the first run still says `SETUP INVALID: app not active`, the next suspect is the activation request itself (macOS may refuse `activate(ignoringOtherApps:)` when another app is in use); then `open` starting it already frontmost is the thing to rely on.
