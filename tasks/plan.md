# Implementation Plan: Telekin 1.8.1, menus are Core values (R11)

Snapshot: spec 1.8.1, source commit `0b5e87dcadb37d64beba0c8bc86c8e72a1d88d1b` (was 1.8.0, `7e99a41`). Diff against
the last snapshot: new architecture rule **R11** and removed "Bo, date" markers in Spec.allium and UI.yaml (no
behaviour change). Only R11 touches the code.

R11: what a menu offers (titles, order, enabled state, the event per item) is a Core function; the view turns each item
into a control and adds no title, condition or event of its own. Covered: the row's context menu, the input menu, the
key menu, record items included. Tests check the descriptions, not SwiftUI.

## State now

| Menu | Now |
|---|---|
| input menu | Core `DeviceRuntime.inputMenu` describes buttons and sticks; the "Record Controller…" item, its condition and the "Buttons" / "Direction" titles live in `Menus.swift` |
| key menu | all in `KeyMenu.swift` (view): record item, groups, titles, checkmark |
| row context menu | all in `LayerList.swift`: titles, enabled conditions, events, Move/Copy target lists |

## Design

- New `Sources/TelekinCore/Menus.swift` (Core, Foundation only):
  - `RowMenu` / `RowMenuEntry` (`item`, `submenu`, `divider`) / `RowMenuItem(title, enabled, action)` and
    `RowMenuAction` (`recordController`, `recordKeyboard`, `setEnabled(Bool)`, `duplicate`, `move(to:)`, `copy(to:)`,
    `delete`) with `event(for: rowID, newID:) -> Event?`: the Core event of the item; `nil` for the three that are not a
    plain event (`recordKeyboard` is view state, move/copy go through the conflict alert). `DeviceRuntime.rowMenu(for:apps:)`.
  - `KeyMenu` (record item, groups with parts and items, checkmark) from `KeyMenu.make(current:keys:)`; the layout's
    letters, digits and punctuation come in as a value (`KeyboardLayout` reads the system, it is Edge).
  - The input menu gets its record item: `InputMenu.record` (title, present when asked for and connected).
- The three views only loop over the description. `choiceButton` stays as the rendering of an item.
- Out of R11's named list, kept as they are: the effect menu and the modifier keycap menu (spec: "row's context menu,
  the input menu and the key menu"). See Open Questions.

## Tasks

- T1 Row context menu as a Core value (test-first), view renders it.
- T2 Key menu as a Core value, view renders it.
- T3 Input menu: record item in the Core description.
- Checkpoint: `make test`, `make check`, `make app`; grep shows no `Button(` with a title literal in the three menu views.
- T4 Version 1.8.1, README, DECISIONS, report.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Menu behaviour changes by accident | Med | Core tests pin the 1.8.0 titles, order, enabled states, events; menus are not rendered on screen (not testable here), so Bo's list gets the three menus |
| Duplicate's new id | Low | the action carries no id; the view passes a fresh `UUID()` at click time, so a second Duplicate from the same open menu works |

## Simplifications from planning

None.

## Open Questions

- R11's review check reads "no `Button` in a menu view built outside such a description", but the covered list names
  three menus. The effect menu (`EffectMenuItems`) and the modifier menu (`ModifierMenuItems`, with Remove) also hold
  buttons. Built to the named list; goes under the report's *Questions*.
