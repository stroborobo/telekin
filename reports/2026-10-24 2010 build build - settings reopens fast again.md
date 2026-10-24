---
type: report
description: "Reopening the Settings window is fast again (about 35 ms instead of 430 ms); the first opening is unchanged."
created: 2026-10-24T20:10:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

Reopening the Settings window is fast again (about 35 ms instead of 430 ms); the first opening is unchanged.

Follow-up run to the earlier report `2026-10-24 1940 build build - selection has one source.md`; no new snapshot.

- Measured first (`probe/settings-open-timing.py`, release builds, Bo's real settings file, time from the `showSettings` call until the window is ordered front and drawn once):

  | Build | first opening | reopening |
  |---|---|---|
  | baseline `4b1f3a9` | 687 ms | 7–39 ms |
  | `f595472` (after the selection run and the concept session's fixes) | 665 ms | 419–438 ms |
  | this run | 688–702 ms | 31–37 ms |

- Cause: my selection run built a new `SettingsView` (a `NavigationSplitView` with the whole page) on every reopening, to re-apply the initial rule. The first opening was never slower than the baseline.
- Fix: the view stays; `Store.settingsReopened` fires when a closed window is shown again and `SettingsView` re-applies the rule from it (one `selection`, still one source of truth).
- The concept session's fixes `66b0f0b` (view built once on first opening, menu shortcuts dropped) and `f595472` (no `window.title`) are fine and kept. After `f595472` the title is `Joy-Con (R)` after the first turn of the run loop; at the end of the `showSettings` call itself it still reads "Untitled", so the window may show that for one frame.
- Title, highlight and page agree on first opening: the snapshots `window-start-connected` and `window-start-detected` (round 5) show all three on the same item; the probe shows the real window's title is the selected device's name. The reopening path (rule re-applied while hidden) is not covered by a test or snapshot.
- 172 tests green. Not verified on the installed app (the concept session installs). `settings.json` was unchanged by the probe runs (checksum).

# Spec proposals

None.

# Questions

None.

# Worth checking

- The first opening takes about 690 ms in the baseline too, before any selection change. It is SwiftUI building the window; I did not look for a cause (out of scope: not a regression). If it bothers Bo, that is a task of its own (for example building the window at launch while hidden).
- Keeping the view on reopening keeps its page state (selected row) until the rule moves the selection; spec silent.
