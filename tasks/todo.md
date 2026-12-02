# Telekin 1.9.1

## T1 Core: drawn names in input menus
- [x] `InputMenuItem.drawnName`: label name when the input has no symbol, else nil; one rule with `Chip`.
**Verification:** `make test`.

## T2 View: menus draw the name
- [x] input, modifier and add-modifier menus show the outlined short name beside the title.
**Verification:** `make check`, `make app`.

## T3 Scroll only when the row is not fully visible
- [x] Core `rowNeedsScroll(row:viewport:)`; LayerList checks the row's frame after layout.
**Verification:** `make test`, `make app`.

## T4 Row selection after a menu
- [x] mouse-down monitor in the row selects it.
**Verification:** `make check`, `make app`.

## Checkpoint
- [x] tests, check, app green.

## T5 Version 1.9.1, docs, report
- [x] `Info.plist`, README, DECISIONS, report, message.
