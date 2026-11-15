---
type: report
description: "SL and SR show as text in a thin rounded outline that sits beside the symbols like a sibling; the same look for any input without a symbol."
created: 2026-11-15T19:53:25+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 96f2bc813fc90123fc73c0fc36850fb53eb53c4c
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up run to `2026-11-15 1949 telekin build - bigger symbols and first-open menus.md`. Version stays 1.2.0; the build number is the commit count. 248 tests green, `make app` builds.

- SL and SR have no symbol any more (core table, one test).
- `Chip(input:on:)` draws an input without a symbol as its short name in a rounded outline 18 pt high (corner 4 pt, line 1.7 pt, bold 9.5 pt letters, at least 22 pt wide). This covers SL/SR and any gamepad element without `sfSymbolsName`. The name stays the tooltip and accessibility label.
- Snapshot `chips-zl-sl` (ZL, SL, SR, L side by side): the outline and bold letters look close to the ZL and L symbols; the weight and letter size match to my eye. Differences: the symbols' rectangles have a flat bottom and rounded top corners, the outline is a plain rounded rectangle, and the symbols are a touch wider. The first try (line 1.3 pt) looked too light beside ZL; 1.7 pt is the pick. Only the light render was looked at.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The letter size (9.5 pt) was matched by eye against the ZL symbol in the snapshot, not measured.
- A long name (a gamepad element without a symbol and a long localizedName) widens the outline; nothing shortens it.
