---
type: report
description: "Nothing changes for a user: a debug run (snapshots, overlay probes) no longer loads Telekin's real settings file and label cache when it quits; a remembered gamepad description is shown whole."
created: 2026-11-16T16:55:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: a9f1ef39d518c4c5fce2e257d8e8a76bb00835f2
agent: claude/claude-sonnet-5-5
---

# Result

Nothing changes for a user: a debug run (`--snapshot`, overlay probes) no longer loads Telekin's real settings file and gamepad label cache when it quits. Version 1.2.10, commit `ed3589e`.

State: `make test` 432 tests green (431 before, +1), `make check` passes, release build and `make app` build, the 44 snapshot PNGs are identical to the 1.2.9 run byte for byte.

- **The fix** (`AppDelegate.swift`): `started` is false until the normal start runs (a debug probe returns before it). `applicationWillTerminate` returns at once while `started` is false, so the quit no longer creates the lazy `Store`, which loads both files. The comment on the lazy store says what holds now.
- **How it was checked** (a run whose files are throwaway copies, not a test: `AppDelegate` is in the executable target, which has no tests): `CFFIXED_USER_HOME=<throwaway home>` with an unreadable (`not json`) `settings.json` and `gamepad-labels.json` in it. Before the fix the snapshot run moved the settings file aside (`settings.broken-<time>.json`). After the fix the snapshot run and the overlay demo (`--overlay-demo "Xbox One" 60 light`) leave both files as they were and create none. I also read the quit path: `applicationWillTerminate` is the only place a debug run reaches the store.
- **Remembered description shown whole** (UI.yaml `gamepad_not_connected`): the code already did it, because the reducer applies the generic labels only to a type with no remembered description and replaces `InputLabels` as a whole. A test now holds it (`aRememberedDescriptionShowsExactlyWhatItsDeviceShowsAndTheGenericOneIsNotMixedInKeyByKey`): a symbol-less input shows its name as text; a key the device never described shows the key, not the generic L2 or R1.

# Spec proposals

None.

# Questions

None.

# Worth checking

- **My own earlier debug runs loaded Bo's real files.** The `--snapshot` runs I made in the runs for 1.2.3 to 1.2.9 ran against the real home folder, so each loaded `~/Library/Application Support/Telekin/settings.json` when it quit (and, from 1.2.9 on, would have loaded the cache; the cache folder `~/Library/Caches/Telekin` does not exist, so none was created). Load never writes unless the file is version 1 (migrated) or unreadable (moved aside). Checked read-only by directory listing: no `settings.broken-*` file exists; `settings.v1.json` is from 15 October (the migration long ago); the only `settings.json` write today is at 16:35. I cannot name who wrote it: Bo's installed `/Applications/Telekin.app` runs and saves changes, and the reducer's `.quit` cannot change settings (`Store.send` saves only when settings differ), so I believe it was not one of my runs; that is an inference, not a check. The `CLAUDE.md` rule says probes never touch the real settings; this is where it was broken, and I did not notice the quit path before this spec. From now on I run debug builds only with a throwaway home.
- Not run: the normal app start; no real file was opened in this run (the checks above used the throwaway home).
- The `started` flag is one rule (the quit does nothing without the normal start); the alternative, an optional `Store` created in `applicationDidFinishLaunching`, would touch every closure that reads the store, so I took the flag (open point, decided).
