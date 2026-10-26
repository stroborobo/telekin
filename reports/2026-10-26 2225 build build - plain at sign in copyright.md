---
type: report
description: "The copyright holder address uses the normal at sign, so it can be copied and read as an e-mail address."
created: 2026-10-26T22:25:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 8b1e75c41e11e48697694703b24776ac5f8f6972
agent: claude/claude-sonnet-5-5
---

# Result

The full-width at sign (U+FF20) in the copyright holder is replaced by the ASCII one (U+0040) in `Info.plist`, `LICENSE` and the README. Corrects `2026-10-26 2218 build build - copyright holder is the email address.md`, which described the full-width character as intended; that report is unchanged.

- Replaced by Unicode code point, not by pasted text. `grep -c $'\xef\xbc\xa0'` gives 0 for all three files; `plutil -lint` ok; `make app` builds and the bundle reads back `© 2026 bo@kbct.de`.
- Commit `fix(app): plain at sign in the copyright holder`. Tests not rerun (no Swift code changed). Nothing installed.
- The reports 2218 and this one still contain the full-width character as text, on purpose (they describe the mistake).

# Spec proposals

None.

# Questions

None.

# Worth checking

None.
