# Implementation Plan: Telekin 1.7.1, review findings of 1.7.0

Same snapshot (`507d595`), no spec change. Findings: area outline hidden by cards; the drop rule has two copies; `dragged` survives a drag without a drop; two highlight states.

- T1 Core: one drop rule (`canDrop`), `ListArea.accepts`, `droppedRow(payload:dragged:among:)`; tests.
- T2 UI: `ScopeDrop` uses them and hands the row it captured at drop time; one highlight state; `dragged` and the highlight cleared when the mouse button is up; outline drawn as an overlay.
- T3 Snapshot check before/after, 1.7.1, docs, report.

Open questions: none.
