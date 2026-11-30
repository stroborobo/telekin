---
type: report
description: "Telekin 1.6.1: a settings file with version 0 is moved aside, app names trim cleanly after a vendor prefix, the scope bar keeps its alphabetical order when the selected app comes from the » menu, and the new behaviour has sharper tests."
created: 2026-11-30T15:56:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 86665c2765ec0d3f0459f588ed6a4ad82f226f93
agent: claude/claude-sonnet-5-5
---

# Result

The five review findings of 1.6.0 are fixed; behaviour changes only where the findings say so.

Follow-up run to `reports/2026-11-30 1551 telekin build - apps can leave out All Apps, Ignore added.md`. The snapshot only adds `layers.scope.app.general.include.shown`, which 1.6.0 already did. `make test` passes (525 core tests, 29 shell tests), `make check` holds, `make app` builds (version 1.6.1). Not run: `make probe-ui`, the running app with a controller.

| Finding | What changed | Test |
|---|---|---|
| 1 version below 1 | Migrations run only for versions 1 to 4; 0 and negative fall through to "unknown version", the file is moved aside. | `aFileThatDoesntAddUpIsMovedAside` gets versions 0 and -3; it failed with the old `<= 4` guard (checked). |
| 2 `shownName` | The rest after the prefix is trimmed; a blank rest keeps the whole name. | `aShownNameIsTrimmedAfterThePrefix` |
| 3 width estimate | `tapOnly(row, generalCounts: includesGeneral(row.forApp))`. | Pure effect on layout; no test. |
| 4 scope bar order | The split is `splitApps` in the core; the selected app from » stays in the bar at its sorted place. | `aSelectedAppFromTheOverflowKeepsItsSortedPlace` |
| 5 tests | Ignore at the reducer (press starts, ends, replaces the general row; free stick); ignore modifiers count and make their input tap-only; include-off fires nothing (press ZR, A); a general extra modifier does not make an input tap-only in an include-off app; switching on starts nothing for a held input; `offersIgnore(inApp:current:)` as a pure helper used by the menu. | `AppMappingTests` |

Limit, not fixed: the » menu items have no context menu (SwiftUI `Menu` cannot show one), so Remove from a context menu works only for apps in the bar. A general row in an app's view counting the app's modifiers for tap_only is kept (`tap_badge`).

# Spec proposals

None.

# Questions

None.

# Worth checking

- The app version is 1.6.1; the spec file header still says 1.6.0, so README and DECISIONS name spec 1.6.0 with the new source commit.
- The test for Ignore on the free stick checks the reducer output and that `ActionEventState` sends no event; no real stick was moved.
- Not tried by hand: the scope bar with many apps and a selected app from », the width of a row in an include-off app.
