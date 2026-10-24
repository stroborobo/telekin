---
type: report
description: "The Settings window title is the page's title (device name or General) from the first opening on, instead of staying Untitled."
created: 2026-10-24T20:20:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

The Settings window title is the page's title (device name or General) from the first opening on, instead of staying Untitled.

Follow-up run to `2026-10-24 2010 build build - settings reopens fast again.md`; no new snapshot.

- Reproduced on the real window with the probe `probe/settings-title.py` (built with `make app`, so the app bundle with `LSUIElement`; the permission-prompt opening at launch is left out because it hid the bug). Before: "Untitled" at the opening, 0.5 s later and after switching to General; right only after a close and reopen.
- Cause: `NSWindow(contentViewController:)` followed by `window.styleMask = …` (and `toolbarStyle`). The hosting controller's title bridging does not reach a window whose style is changed after the controller is attached; the first opening stays "Untitled". My earlier probe missed this: it read the title in a bare release binary and after the launch-time opening, where the window was already shown once.
- Tried: `sceneBridgingOptions = [.title, .toolbars]` changed nothing.
- Fix (`AppDelegate.showSettings`): create the window with its style mask, then attach the controller. No second writer: `window.title` is not set anywhere; the pages' `navigationTitle` is the only source.
- Verified on the real window, two runs: title is the device name at the opening and 0.5 s later, "General" after switching to General, and the device name again after close and reopen (the initial rule re-applied). Hand-built `contentRect` equals the previous size (1000×520, centred).
- 172 tests green. Not verified on the installed app (the concept session installs); not verified by clicking the sidebar, the probe switches the page from inside the view.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The probe on a bare `.build/release` binary does not show the bug; only the app bundle does. Future window probes should run `make app`.
- The earlier report's claim that the title is right after the first turn of the run loop was wrong for the installed app.
