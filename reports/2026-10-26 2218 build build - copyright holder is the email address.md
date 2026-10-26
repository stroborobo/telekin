---
type: report
description: "The copyright holder in the About panel, the license and the README is now the e-mail address instead of the name."
created: 2026-10-26T22:18:30+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 8b1e75c41e11e48697694703b24776ac5f8f6972
agent: claude/claude-sonnet-5-5
---

# Result

The copyright holder is `bo＠kbct.de` (with the full-width at sign U+FF20, as requested) in `Info.plist` (`NSHumanReadableCopyright`), `LICENSE` and the README's License section. Follow-up to `2026-10-26 2217 build build - version 1.0 and pre-publish preparation.md`, which said "Bo"; that report is unchanged, this is a new commit (`docs(app): e-mail address as copyright holder`), no rewrite.

- `plutil -lint` ok; `make app` builds and the bundle reads back `© 2026 bo＠kbct.de`.
- The README's License line, which had no holder before, now names it too.
- Tests not rerun (no Swift code changed). Nothing installed.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The at sign is the full-width character on purpose (copied exactly from the request); anyone who copies the address from the About panel gets that character.
- The earlier history-check finding about the e-mail address in every commit author still stands.
