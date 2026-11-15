---
type: report
description: "Input mapped to F12, arrows, Home/End, Page Up/Down or Forward Delete now sends the key with the fn flag, like a keyboard, so system shortcuts on these keys (F12 as Dictation) can fire."
created: 2026-11-15T22:19:20+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 59bd1c0e20523ed7136417df3dca0574a7971d21
agent: claude/claude-sonnet-5-5
---

# Result

An input mapped to an arrow, navigation or function key now posts the key event with the fn flag, like a real keyboard (version 1.2.1, build 208).

- Snapshot 1.2.1 changes one rule: the key event of these keys carries fn by itself, without an fn key event and also when the combo has no fn. The spec was read as a diff against 1.2.0; nothing else changed.
- Fix in `KeyStroke.events(down:)` ([KeyCombo.swift](Sources/TelekinCore/KeyCombo.swift)): the key event's flags get `.function` when the key is in the existing `impliesFn` set (everything named except Esc, Return, Tab, Space, Delete). Modifier events are unchanged. `ActionOutput` already turns the flags into `maskSecondaryFn`, so the shell needed no change.
- Tests (4 new, 1 changed, 252 green): F12 and the arrow, navigation and Forward Delete keys carry fn on down and up; no fn key event is added; a combo with ⌘ keeps its modifier events as before; Esc, Return, Tab, Space, Delete stay without fn. The test for a plain key now uses A instead of F12. Checked red against the old code first.
- Version 1.2.1 in `Info.plist` and README. No allium needed here.
- Not verified: Dictation actually starting on F12 (needs Bo's keyboard shortcut setting; the spec cites its own probe of 2026-11-15). Only the flags of the produced events are tested; the posting itself was not run.
- Plan: no `/plan` files written; the change is one function. `tasks/` is unchanged.

# Spec proposals

None.

# Questions

None.

# Worth checking

- A combo that already has fn on such a key (recorded fn+F12) stays the same: the flag is a set, and the fn key event (63) still goes out for it.
- Shortcuts bound to these keys *without* fn in other apps (e.g. a plain ← in an editor) still match: macOS keyboards set fn on arrows themselves, so apps already expect it. Not tested against a real app here.
