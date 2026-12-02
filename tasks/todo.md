# Telekin 1.8.1

## T1 Row context menu as a Core value
- [ ] Core `rowMenu`: Record Controller… (enabled when connected), Record Keyboard… (enabled for a key combination), Enable/Disable, Duplicate, Move to ▸, Copy to ▸ (only with known apps; targets All Apps + apps by bundle id, not where the row is), divider, Delete.
- [ ] `RowMenuAction.event` gives the Core event per item, nil for recordKeyboard/move/copy.
- [ ] `LayerList.contextMenu` renders it, no title or condition of its own.
**Verification:** failing test first; `swift test --filter MenuTests`. **Files:** `Sources/TelekinCore/Menus.swift`, `Tests/TelekinCoreTests/RowMenuTests.swift`, `LayerList.swift`.

## T2 Key menu as a Core value
- [ ] Core `KeyMenu`: Record Keyboard…, section Key with the five groups, titles and order, checkmark on the current key.
- [ ] `KeyMenuItems` renders it.
**Verification:** failing test first. **Files:** `Menus.swift`, `Tests/.../KeyMenuTests.swift`, `KeyMenu.swift`.

## T3 Input menu record item
- [ ] `InputMenu.record` present only when asked for and connected, titled "Record Controller…".
- [ ] `InputMenuItems` renders it.
**Verification:** failing test first. **Files:** `InputMenu.swift`, `InputMenuTests.swift`, `Menus.swift`.

## Checkpoint
- [ ] `make test`, `make check`, `make app` green.

## T4 Version 1.8.1, docs, report
- [ ] `Info.plist` 1.8.1, README, DECISIONS (per-version note, R11 entry, counts), report committed and sent.
