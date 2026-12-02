# Telekin 1.8.0

## T1 Core: `.duplicateMapping` event (test-first)
**Acceptance:**
- [x] Event creates a mapping with a new id, same `forApp`, modifiers, input, action as the original, `enabled == false`.
- [x] The original stays unchanged; the copy never applies and never shows as a duplicate of the original while off.
- [x] Refused (state unchanged) while an input recording runs, for an unknown id, or an already used `newID`.
- [x] Emits `.followRow(newID, focusAction: false)`.

**Verification:** `swift test --filter AppMappingTests`; failing test first.
**Dependencies:** none. **Files:** `Sources/TelekinCore/Reducer.swift`, `Tests/TelekinCoreTests/AppMappingTests.swift`. **Scope:** S.

## T2 UI: Duplicate item and renamed record labels
**Acceptance:**
- [x] Row context menu: Record Controller…, Record Keyboard…, Enable/Disable, Duplicate, Move to, Copy to, Delete (as in UI.yaml).
- [x] Input menu says "Record Controller…", key menu says "Record Keyboard…"; no "Record on Controller" / "Record Keys" left outside `spec/`, `reports/`, docs history.
- [x] Duplicate sends `.duplicateMapping(row.id, newID: UUID())`.

**Verification:** `make test`, `make check`, `make app`; `grep -rn "Record on Controller\|Record Keys" Sources Tests`.
**Dependencies:** T1. **Files:** `LayerList.swift`, `Menus.swift`, `KeyMenu.swift`. **Scope:** S.

## Checkpoint: after T1-T2
- [x] Tests, `make check`, `make app` green.

## T3 Version, docs, report
**Acceptance:**
- [x] `Info.plist` 1.8.0; README names spec 1.8.0 and source commit `7e99a41`; `docs/DECISIONS.md` per-version note, decisions, counts.
- [x] One report in `reports/`, committed; sent to the calling session.

**Verification:** `make test` counts match the docs; `git status` clean.
**Dependencies:** T2. **Scope:** S.

## Checkpoint: complete
- [x] All of the above; nothing outside the repo written.
