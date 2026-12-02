---
type: report
description: "No change a user notices: the row's context menu, the key menu and the input menu are now described by the Core (R11) and the views only render them."
created: 2026-12-02T13:18:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 0b5e87dcadb37d64beba0c8bc86c8e72a1d88d1b
agent: claude/claude-sonnet-5-5
---

# Result

The three menus R11 names (row context menu, input menu, key menu) are Core values; their items, order, enabled state and events are tested, and the views loop over them. The rest of the 1.8.1 snapshot (the "Bo, date" markers dropped from Spec and UI) needs no code. App version 1.8.1; 547 core and 29 shell tests, `make check` and `make app` pass.

- `Sources/TelekinCore/Menus.swift` (new): `DeviceRuntime.rowMenu(for:apps:)` with `RowMenuEntry` / `RowMenuItem` / `RowMenuAction` (`event(for:newID:)` gives the Core event, nil for Record Keyboard… and Move to / Copy to); `KeyMenu.make(current:layout:)` with `LayoutKeys` (the layout's letters, digits and punctuation are passed in; `KeyboardLayout` is shell code).
- `InputMenu` gained the record item (`recordTitle`, `offersRecord`), `buttonsTitle`, `directionsTitle` and the modifier chip's Remove (`removeTitle`, `offersRemove`); `MappingRowView` passes `remove:` instead of building a Button.
- Views: `LayerList.contextMenu`, `KeyMenuItems`, `InputMenuItems` render the descriptions and add no title, condition or event; a click on Duplicate makes its new id then.
- Tests: `RowMenuTests` (7), `KeyMenuTests` (3), three new in `InputMenuTests`.
- Not looked at on screen. For Bo's list: right-click a row (items, order, greyed items without a connected device or without a key action, Move to / Copy to lists), the key keycap menu (groups, checkmark), the input chip menu (Record Controller…, Remove on a modifier chip). No behaviour change intended.

# Spec proposals

None.

# Questions

## Does R11's review check cover the effect menu and the modifier keycap menu too?
From: Architecture.md R11. The rule's list names the row's context menu, the input menu and the key menu, but its review check reads "no `Button` in a menu view built outside such a description". `EffectMenuItems` (titles via `effectLabel`, the Ignore condition `offersIgnore`) and `ModifierMenuItems` (title "Modifier", the Remove button) still build their buttons in the view. Built to the named list.
- [ ] A: the three named menus only (as built); the review check is narrowed to them
- [ ] B: the effect menu and the modifier menu become Core values too (a later run)

# Worth checking

- Duplicate's new id: the action carries none; `RowMenuAction.event(for:newID:)` takes it and the view passes `UUID()` at click time, so a second Duplicate from an open menu is not refused as a used id.
- Delete keeps its destructive role in the view (styling of an item, not a title, condition or event).
- The input menu's record and remove items carry a title only; their event is the caller's (a recording of this chip's row, a chain change), as the chosen input already was.
- The "Modifier" section of UI.yaml `input_menu` (key modifiers) belongs to the modifier keycap menu, not to the input chip menu; left in `ModifierMenuItems` (see the question).
