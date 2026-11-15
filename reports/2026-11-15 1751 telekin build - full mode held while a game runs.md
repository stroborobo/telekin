---
type: report
description: "While any running app declares a games category, connected Joy-Cons stay in full report mode in both stick modes, so a game no longer sees them re-added every few seconds."
created: 2026-11-15T17:51:47+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 9dea672f1b9bc10d24470f599ef7d1350a5022cd
agent: claude/claude-sonnet-5-5
---

# Result

While a game runs, Telekin holds every connected Joy-Con in full report mode in both stick modes (version 1.1.2).

- Detection: `Sources/Telekin/GameWatcher.swift` reads `LSApplicationCategoryType` of every running app (`NSWorkspace`, refreshed on launch and terminate); `isGameCategory` in `Sources/TelekinCore/Game.swift` matches `public.app-category.games` and `*-games`. `probe/game-category.sh` read the category of a stub game from a separate process without a prompt.
- Mode rules in `ModeMachine.gameChanged`: precise never sleeps while a game runs, its linger restarts when the last game quits; simple holds full, then requests simple when the last game quits. A pending connect battery read still happens first.
- Simple stick mode while held in full: the analog stick becomes 8 sectors (`hat(fromStick:)`) through the existing `simpleStick`, so mappings and fixed speed are as before.
- 216 tests green (13 new), `make app` builds. **Not tried** with World of Warcraft or a real Joy-Con, and not run inside the Telekin process against a real game; the probe ran outside it with the same API calls.

# Spec proposals

None.

# Questions

None.

# Worth checking

- The sector borders for the analog-to-8-way mapping (45° around each axis and diagonal, borders at 22.5°) are open in the spec; I decided them. The stick has already passed the dead zone before the mapping.
- A game that starts or quits while a precise Joy-Con sleeps: start asks for full mode at once and ignores the stick until a full report confirms it; no extra rule needed.
- Unreadable Info.plist counts as no category.
- Version bumped to 1.1.2 like earlier snapshots.
