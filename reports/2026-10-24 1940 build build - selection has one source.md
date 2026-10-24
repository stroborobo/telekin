---
type: report
description: "The Settings window highlights, titles and shows the same item from the first opening on, preferring the first connected configured device."
created: 2026-10-24T19:40:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

The Settings window highlights, titles and shows the same item from the first opening on, preferring the first connected configured device.

- Cause: `SettingsView` had `selection` (starts nil, bound to the sidebar) and a derived `current` (page, title); with nil the sidebar showed no highlight. Now there is one non-optional `selection`, initialised from the rule; `current` is gone.
- Core: `initialSelection(of:)` in `Sources/TelekinCore/Selection.swift`, 4 tests written first (`InitialSelectionTests.swift`). 172 tests green, `make app` builds.
- Shell: a selected type that disappears is replaced by the same rule; `showSettings` builds a fresh view when the window was closed, so each opening applies the rule to the current devices.
- Snapshots `window-start-connected` and `window-start-detected` added (debug `--snapshot`); both show highlight, title and page naming the same item.
- Plan extended in place (round 5) in `tasks/`.
- Not verified on hardware: a restart with a real Joy-Con connected (Bo).

# Spec proposals

None.

# Questions

None.

# Worth checking

- Fresh view per opening: spec silent on reopening after close; I chose to re-apply the initial rule, at the cost of losing page state (selected row) on reopen.
- Devices connecting while the window is open do not move the selection; the rule is for the initial selection only.
- "First" means the order of `state.devices`, the sidebar's order.
