---
type: report
description: "With Settings closed, the view comparison is not run at all any more; the other R9 rules were already met. Version 1.4.4."
created: 2026-11-24T01:58:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 3ca434d836bf8ce3dcb37cd0219ab2455681db01
agent: claude/claude-sonnet-5-5
---

# Result

With Settings closed, the view comparison is not run at all any more; the other R9 rules were already met. Version 1.4.4, commit `c22cde4`. Follow-up to `reports/2026-11-24 0150 telekin build - live input no longer redraws settings.md` (1.4.3).

- `make test`: 484 tests green (2 new Core tests, the Store recording test extended), `make check` passes.
- **Fix:** in 1.4.3 `Store.state`'s `willSet` called `viewsHear` on every event, also while hidden. It now checks `settingsShown` first (`Store.swift`).
- **Already true, now tested:** "anything else counts as a change": `viewsHear` blanks only the live-input fields in a copy and compares the rest, so a new field over-notifies. New Core tests: live input counts as a change while a recording runs; a recording starting or ending counts. The Store test now also checks that a recording's start and end notify.
- **Smoke item:** no code for the removed "tap badge" wording; this answers the question of the 1.4.3 report.
- **Not verified:** the load probe with a virtual pad (smoke list), as before.

# Spec proposals

None.

# Questions

None.

# Worth checking

- None beyond the 1.4.3 report's notes.
