# Plan: Telekin 1.9.1 (spec source commit 04f01e1)

Three UI.yaml changes, no Core model change, no settings file change.

## Decisions
- (c) The Core says which menu items are drawn names: `InputMenuItem.drawnName` is the label's name when the input has no symbol, else nil: the same rule as `Chip(input:)`. The view draws it (AppKit image, chip metrics) beside the item's title. R11 holds: the rule is a Core value.
- (a) Duplicate already emits `followRow` (Reducer). The scroll becomes conditional: a pure Core decision `rowNeedsScroll(row:viewport:)`; the shell measures the row and the scroll view through AppKit anchor views (macOS 14 target: no `onScrollGeometryChange`), after the new row is laid out. Fully visible: nothing scrolls.
- (b) The failure (a click after a row menu was open does not select) cannot be reproduced from here: a real click would take Bo's focus. The fix is reasoned: the selection also comes from a mouse-down seen by an AppKit local monitor of the row (same window, inside the row, no ctrl), which does not depend on SwiftUI's tap state; the tap gesture stays. Unverified: goes into the report and onto Bo's test list.

## Tasks
1. Core: `drawnName` on input menu items (test first).
2. View: menus draw the name (input, modifier, add modifier menus).
3. Core: `rowNeedsScroll` (test first); LayerList scrolls only when needed.
4. View: mouse-down selection of the row.
5. Version 1.9.1, README, DECISIONS, report.

## Risks
| Risk | Mitigation |
|---|---|
| (b) fix does not cure the cause | tap gesture kept; report says unverified; Question in report |
| anchor frames wrong while the lazy stack builds rows | row not registered or not inside -> old scroll path |
