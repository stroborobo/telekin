# Implementation Plan: Telekin 1.6.1, review findings of 1.6.0

Spec snapshot: source commit `86665c2` (adds `layers.scope.app.general.include.shown`: the All Apps heading and switch always
show in an app's view; the 1.6.0 code already does). Follow-up run to `reports/2026-11-30 1551 telekin build - apps can leave out All Apps, Ignore added.md`.
Checks: `make test`, `make check`, `make app`.

Vertical slices, each: failing test, fix, commit.

- T1 Settings file: version below 1 is an unknown version (moved aside, no rewrite, no backup).
- T2 `shownName`: trim the rest after the prefix; blank rest keeps the whole name.
- T3 Width estimate passes the row's `generalCounts` to `tapOnly`.
- T4 Scope bar: the selected app from the » range keeps its sorted position (pure function, tested).
- T5 Tests: ignore at reducer level (also free stick), ignore modifiers count / tap-only, include-off fires nothing, general extra modifier and tap-only,
  switching on starts nothing, `offersIgnore` helper for the effect menu.
- T6 Version 1.6.1, README spec commit, DECISIONS, report.

Not changed (per the review): » menu items have no context menu (SwiftUI `Menu` cannot); a general row in an app's view counting the app's modifiers
for tap_only follows `tap_badge` in the UI spec.

Open questions: none.
