# Implementation Plan: Telekin 1.7.0, drag rows inside an app's view

Spec snapshot: source commit `507d595` (`Telekin - UI.yaml`: `row.drag.list_targets`, DD-32, preview `list_drag`; spec file version 1.7.0, no rule change).
Checks: `make test`, `make check`, `make app`; previews rendered offscreen with `--snapshot`.

- T1 Core: `ListArea` (app area, All Apps area): the target scope each area stands for, and whether it takes drops (All Apps area only while the app includes the general ones). Tests.
- T2 UI: `ScopeDrop` takes a highlight binding instead of the scope bar's `dropTarget`; `LayerList` wraps the app's part (hint, layers) and the All Apps part (header, general layers) in drop areas with the accent highlight; `DeviceDetail` keeps the list highlight and shares the scope bar's drop handler (same events, conflict alert, modifier keys).
- T3 Preview `list_drag` and snapshot.
- T4 1.7.0 in `Info.plist`, README, DECISIONS, report.

Decisions: highlight is its own state (`ListArea?`), not `ScopeTarget`, so the scope bar item of the shown app is not lit with the area. Not under All Apps' own view. The Compatibility block stays outside both areas.
Open questions: none.
