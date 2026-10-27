---
type: report
description: "Probe builds can no longer read or save Bo's real settings file; the rule is written down in CLAUDE.md."
created: 2026-10-27T18:10:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: a446b1639b919f68cd7a9c712936061db9b1b79a
agent: claude/claude-sonnet-5-5
---

# Result

Probe builds can no longer read or save Bo's real settings file. Follow-up run to `reports/2026-10-27 1750 telekin build - dead zone capped at 90 percent.md`.

- Cause: the instrumentation in `probe/settings-first-open.py` used `TELEKIN_PROBE_SETTINGS` but fell back to the real path when it was unset (the sidebar probes of 2026-10-24).
- Now the instrumented app stops with a fatal error when the variable is missing or points into `~/Library/Application Support/Telekin/`. Checked on a scratch copy built with `swift build`: both cases abort, a path outside the folder is accepted.
- The shipped app has no override; nothing in `Sources/` changed.
- Rule recorded in the new `CLAUDE.md` (the project's own rules, per `autoforge.md`) and in `probe/README.md`.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Old probe scripts and patches in `probe/` that run an app bundle built before this change still use whatever that bundle was instrumented with.
- Decided myself: the guard sits in the probe instrumentation, not in a DEBUG override in the app, since probes are release bundles and the shipped app should have no path override (smallest scope).
