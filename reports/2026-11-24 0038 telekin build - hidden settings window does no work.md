---
type: report
description: "With Settings closed, controller input no longer re-renders the hidden window, and reopening still shows the current state at once. Version 1.4.2."
created: 2026-11-24T00:38:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: e33480a5974742a95a49a0464baeef54a38a1c72
agent: claude/claude-sonnet-5-5
---

# Result

With Settings closed, controller input no longer re-renders the hidden window, and reopening still shows the current state at once. Version 1.4.2, commit `19f5e63`.

- `make test`: 478 tests green (3 new), `make check` passes.
- **Cause and fix (R8):** the hidden window's views observed `Store` (`@Published`) and so re-evaluated on every event. `Store` now has no `@Published`; `willSet` on `state`, `storageError`, `runningApps` and `follow` calls `objectWillChange.send()` only while `settingsShown`. `AppDelegate.showSettings` calls `setSettingsShown(true, …)` on opening (one notification, so the views show the current state; no view rebuild, AD-7 stays) and the `willClose` observer calls `setSettingsShown(false, …)`.
- **No system query in a body:** `DevicePage` read `directory.running()`; it now reads `store.runningApps`. The list is read on opening and on app launch/quit (`AppCatalog.watch` in `Edge/Apps.swift`, wired in `AppDelegate`). `AppDirectory` keeps only `icon`. Previews pass `Sample.running`.
- **Test:** new target `TelekinTests` (`Tests/TelekinTests/HiddenWindowTests.swift`, imports the shell with `@testable`) counts the Store's notifications to the views: 0 while hidden over 100 events plus an app list change, 1 on opening, silent again after closing. It counts notifications, not SwiftUI body evaluations.
- **Not done / not verified:** Telekin's CPU while a stick moves with Settings closed, before and after, and the smoke item (Settings reopened shows current devices and selection) were not run: they need a real controller and a probe copy of the settings (`TELEKIN_PROBE_SETTINGS`). Whether SwiftUI really stops evaluating the hidden bodies is inferred from `ObservedObject` reacting only to `objectWillChange`, not measured.

# Spec proposals

## R8 check wording
- Where: `Telekin - Architecture.md`, R8 "checked by".
- Proposal: name the unit test on the Store's notifications as the automatic part, and keep the CPU measurement on the smoke list.
- Reason: a body-evaluation count needs a running window; the notification count is what a test can reach.

# Questions

None.

# Worth checking

- Opening or closing is tied to the window's `willClose`, not to minimising or occlusion: a minimised or covered window still gets updates. The spec says "closed"; minimising is not covered.
- A window shown by `isVisible == false` after a first open counts as hidden; the first opening also goes through `setSettingsShown(true, …)` before the view exists.
- `Store` is now a plain `ObservableObject` with manual notification instead of `@Published`: a new stored property that views read must call `notifyViews()` in `willSet` too.
- New test target `TelekinTests` in `Package.swift` (Swift 5 mode, like the shell).
