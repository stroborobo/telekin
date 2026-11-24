---
type: report
description: "No change for users: test names, messages and a doc comment now say chain where they said place. Version 1.5.0."
created: 2026-11-24T11:00:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45
agent: claude/claude-sonnet-5-5
---

# Result

No change for users: test names, messages and a doc comment now say chain where they said place. Version 1.5.0, commit `158cd3e`. Follow-up to `reports/2026-11-24 1030 telekin build - chains without stick overlap built.md`.

- `make test` 490 tests green (unchanged), `make check` passes. No behaviour change.
- Renamed in `Tests/TelekinCoreTests/AppMappingTests.swift`: four test names (…WithTheSameChainOnly…, aDifferentModifierSetIsAnotherChain, …WithOneChainInTheSameScope, replaceRemoves…WithTheSameChain…), one message ("with one chain"), and the variable `up` of the free-stick scroll test, now `ownScroll`.
- `Sources/Telekin/UI/DevicePage.swift`: doc comment "with the same chain".
- Grepped `Sources/` and `Tests/` for "place": the rest means something else and stays: a position in the layout ("in the same place" of a row's trailing control, a dashed chip "for a place where something can be added"), the move/copy action (`place`, `Placement`, `placeable`), `extra_modifiers.place` (the spec's own key), "the one place that says so", and system API names (`CGEventTapPlacement`).
- The new snapshot (source `85028d45`) changes only the UI.yaml recording warning; the code already uses that wording (see the 1.5.0 report).

# Spec proposals

None.

# Questions

None.

# Worth checking

- The README said 491 tests for 1.5.0; the runs show 485 + 5 = 490. Corrected in this commit; the 1.5.0 report's "491" stays as it was (done is final).
