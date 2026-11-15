---
type: report
description: "Chip symbols fill the chip, the left Joy-Con's arrow buttons have symbols, and the first opening of Settings activates the app after the window is up (likely cause of the dead dropdown menus; not reproduced)."
created: 2026-11-15T19:49:35+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 7689fe6961bfea646c47c90c52147c7c19601af3
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up run to `2026-11-15 1943 telekin build - symbol chips and narrow rows.md`. Version stays 1.2.0; the build number is the commit count. 247 tests green, `make app` builds.

1. Chip symbols: an input's symbol is resizable and 18 pt high in the 22 pt chip (`Chip.swift`). The snapshot shows the letters in the ZR and R symbols readable. Other symbols (the "+" add chip) keep their size.
2. Joy-Con (L) Up/Down/Left/Right: `dpad.up.fill` … `dpad.right.fill` (core table, one test).
3. First-open menus: **not reproduced** (no way to click in the real window from here); the fix is reasoned and unverified.
   - Reasoning: the app has no Dock icon (`LSUIElement`). `showSettings` called `NSApp.activate` first and `makeKeyAndOrderFront` right after, on the first opening in the same turn, so the window was shown while the app was not yet active. A SwiftUI `Menu` pop-up takes no selection while its app is inactive; later openings find the app already active, which fits "only the first time".
   - Change: the window goes up first, then `NSApp.activate`, and `makeKey()` runs once more on the next turn (`AppDelegate.showSettings`). No test is possible for AppKit activation without a UI harness.
   - Second suspect, not changed: a row's `onTapGesture` sets the selection and focus on the first click; that state change could close a menu that is opening. If the menus still fail on the first click after this build, that is the next place.

# Spec proposals

None.

# Questions

## Do the dropdowns work on the first opening now?
From: Bo's report on build 199. I could not check it.
- [ ] A: Bo confirms on the next build
- [ ] B: still broken: look at the row tap gesture next

# Worth checking

- The symbol height is fixed at 18 pt, not scaled with Dynamic Type.
