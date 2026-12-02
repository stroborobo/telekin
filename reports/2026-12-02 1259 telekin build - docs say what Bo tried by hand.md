---
type: report
description: "README and decision notes are current for 1.8.0 and record what Bo has accepted by hand in 1.6.1 and 1.7.2."
created: 2026-12-02T12:59:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 7e99a41e83ba452c3de588e4326d0ecfce23203f
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up to `reports/2026-12-02 1250 telekin build - Duplicate added, record items renamed.md`, at the request of the calling session. Documentation only; no code changed.

- `docs/DECISIONS.md`: the two "Not tried in the running app" lines for 1.6.0/1.6.1 and 1.7.0/1.7.2 now say what Bo tried by hand and accepted: the All Apps switch, Ignore, scope bar order and names, Remove… by right click (1.6.1); dragging rows between an app and All Apps, the highlight, the conflict alert, ⌥ and ⌘ while dragging (1.7.2). Still not tried: adding a new game.
- README already names spec 1.8.0 and version 1.8.0 (from the 1.8.0 run); it has no per-version "tried" lines, so it needed no further change.
- The 1.5.0 line ("Not tried in the running app: the menus, the recording warning, the Compatibility block with an old stick entry") is unchanged: the message did not name it.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The acceptance date 2026-12-02 is the date of the message, not of Bo's try.
