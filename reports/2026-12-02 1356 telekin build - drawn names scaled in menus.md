---
type: report
description: "SL and SR in the input, modifier and add-modifier menus are drawn smaller, as tall as the outline of ZR's symbol beside them, with letters scaled the same."
created: 2026-12-02T13:56:53+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 0ef3c838c704e380b795e5bac44ebdaffbd397b6
agent: claude/claude-sonnet-5-5
---

# Result

The drawn short name in the menus is scaled to the menu's symbols. App version 1.9.2; 580 core and 32 shell tests, `make check` and `make app` pass.

- `DrawnName` (`Chip.swift`) takes a `scale`; `DrawnName.menuImage` scales the chip's drawing (letters, line, corners, padding, height) so the outline is as tall as the outline of ZR's symbol in a menu. The reference is measured at run time: ZR's symbol at the menu font's point size and medium scale, its ink height (non-transparent pixels) over the chip's 15 pt outline: about 0.78 here (11.75 pt outline, letters about 7.4 pt). `choiceButton` (`Menus.swift`) uses it, so all three input menus follow.
- Test: a shell test checks that the ink height of the menu image equals ZR's in the menu within 0.75 pt, is smaller than the chip's 15 pt, and is cached per name.
- Not looked at on screen. For Bo's list: open the Joy-Con input menu and look at SL and SR beside ZR and ZL: same outline height, letters the size of the letters in ZR's symbol.

# Spec proposals

None.

# Questions

## Does the menu show symbols at the size assumed?
From: UI.yaml `menus.input_menu.menu`. The size of the menu's symbols is assumed (menu font size 13 pt, medium scale, what a SwiftUI `Label` with `systemImage` gets); the real menu item could not be read from here (a SwiftUI `Menu` builds its `NSMenu` only when opened).
- [ ] A: Bo confirms the outlines match on screen
- [ ] B: they differ: the scale in `DrawnName.menuSymbol` needs the real value

# Worth checking

- The scale comes from ZR's symbol, as the spec says; every symbol in the menu has its own size, so SL and SR match ZR and ZL, and the other symbols only by family.
