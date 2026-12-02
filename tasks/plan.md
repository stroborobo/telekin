# Plan: Telekin 1.9.2 (spec source commit 0ef3c83)

One change (UI.yaml menus.input_menu.menu): in a menu the drawn short name of SL and SR is scaled to the menu's symbols: outline as tall as the outline of ZR's symbol beside it, letters the size of the letters inside it.

Decision: the reference is measured at run time (ZR's symbol at menu font size, medium scale, its ink height), not hard-coded; `DrawnName` gets a `scale`.

1. Test first: the menu image's ink height equals ZR's in the menu (shell test).
2. `DrawnName.menuImage`, used by `choiceButton`.
3. Version 1.9.2, README, DECISIONS, report.
