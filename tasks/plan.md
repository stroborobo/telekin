# Implementation Plan: Telekin 1.5.1, fixes before the first public release

Spec snapshot: source commit `26b6771` (`spec/files/Telekin - Publish fixes.md`, 20 fixes, no feature, no setting).
The previous plan (spec update 048aec2 and its rounds) is built and lives in git history; this file replaces it.

## Dependency graph

Settings file (1-4) -> Store (12) -> tests. Core small (5-8, 16) are independent. Shell (9-11, 13) independent.
Names (14, 15, 17, 18) touch many files; do them after code fixes so line references stay valid. Makefile (19) and
README (20) last (README quotes the Makefile paths and the bundle id).

## Phases and tasks (vertical: each fix with its test)

- Phase A, settings file: tasks 1-4 (tests in `StorageTests`/`InputFileTests`). Checkpoint: `make test`.
- Phase B, core small: 5-8, 16. Checkpoint: `make test`.
- Phase C, shell: 9-13. Checkpoint: `make test`, `make check`.
- Phase D, names and comments: 14, 15, 17, 18. Checkpoint: `make test`, grep for author name, report numbers, old bundle id.
- Phase E, build and README: 19, 20, `docs/DECISIONS.md`. Checkpoint: `make app` (signing path), `make test`.
- Report in `reports/`.

## Risks / decisions

- Fix 1: `load()` must distinguish "file missing" from "unreadable"; on unreadable the Store must not save until the
  file is fixed. Decision: `Loaded.error` set, and a new `Loaded.writable` flag (false) makes the Store skip saving.
- Fix 9: privacy in release builds only: mapping and bundle-id lines use `.private` unless DEBUG.
- Fix 14: bundle id change loses Accessibility grant, login item, UserDefaults; documented in the report.
- Not touched: `reports/` (except fix 18), `spec/`, `probe/`, `.claude/`, `CLAUDE.md`, git history.

## Open questions

None blocking. Simplifications from planning: none beyond the estimate.
