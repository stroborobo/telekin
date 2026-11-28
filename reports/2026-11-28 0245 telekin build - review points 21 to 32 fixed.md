---
type: report
description: "Telekin 1.5.1 review points: settings files with a gamepad stick direction among the modifiers load in any order, key combinations are written in a fixed order, and the README and notes are corrected."
created: 2026-11-28T02:45:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: f2f076c0ca3e21370bcbe9c1880a41896992f40a
agent: claude/claude-sonnet-5-5
---

# Result

A settings file with a gamepad stick direction and a button among a mapping's modifiers now loads in either order, and key combinations are written in a fixed order.

Follow-up run to `reports/2026-11-28 0221 telekin build - publish fixes 1.5.1 applied.md`; points 21 to 32 of the snapshot's review section are done. `make test` passes (498 core tests, 29 shell tests, three runs in a row), `make check` holds, `make app` builds (version 1.5.1). Not run: `make probe-ui`, `make live-check`, a real controller.

| Point | What changed | Where |
|---|---|---|
| 21 | The array match in the unknown-field check also requires that the values of the keys both sides have agree (arrays as sets), so a button no longer takes a stick direction's element. Test with a gamepad file: five buttons, each with a left-stick direction, both orders; it fails with the old matching (checked by putting the old line back). | `SettingsFile.swift`, `StorageTests` |
| 22 | `KeyCombo` is encoded with its modifiers in menu order (fn, control, option, shift, command). Test `everySetIsWrittenInOneFixedOrder` builds 20 sets of 2 to 5 modifiers in different insertion orders and compares to the fixed order; it fails (16 issues) with `Array(modifiers)` in place of the fix. | `KeyCombo.swift`, `StorageTests` |
| 23 | `.keyNotTypable`: the key and label go to the system log as a private value. | `ActionOutput.swift` |
| 24 | The message for a file that can't be read or moved ends with "Changes are not saved until that file is removed or can be read." | `SettingsFile.swift` |
| 25 | The unknown-key test now puts the key inside a modifier element (and is named so); the dead-zone test checks 500 → maximum as well as -5 → 0. | `StorageTests` |
| 26 | Measuring history removed at the four places; the lowercase comment starts in `HiddenWindowTests` fixed. | several |
| 27 | `Info.plist` says 1.5.1. | `Info.plist` |
| 28 | `experiments/joycon-f12` named nowhere in code or notes. | `tools/hidprobe.swift`, `docs/DECISIONS.md` |
| 29 | README names `~/Library/Preferences/de.kbct.telekin.plist`. | `README.md` |
| 30 | README: git and the Xcode command line tools are needed; the spec's source commit belongs to another repository. | `README.md` |
| 31 | `docs/DECISIONS.md`: version line and test count current, "Not published yet" removed, Input Monitoring "untested" like the README, the folder outside this repo no longer named, typos fixed. | `docs/DECISIONS.md` |
| 32 | README: one line on passing `SIGN_IDENTITY` with the full name when several certificates match. | `README.md` |

The answer to the earlier question (left Joy-Con's full report layout) is taken as given: the comment stays.

# Spec proposals

None.

# Questions

None.

# Worth checking

- **Decision**: point 21 is fixed in the matching, not by sorting the file's arrays before the check, because the check must also work for arrays the loader doesn't write itself (unknown elements still report their path).
- **Decision**: in `docs/DECISIONS.md` the "stray »" in the toolbar list was removed; that sentence describes the scope bar and the original meaning of "»" could not be recovered from the code.
- **Decision**: `docs/DECISIONS.md` line 7 now says the source commit belongs to the spec source (the vault folder path is gone); the commit hash stays as history.
- **Found and fixed on the way**: the new `SettingsHostingViewCursorUpdate` test failed once, depending on test order, because `NSCursor.arrow` is a null pointer before `NSApplication.shared` exists; the suite now initialises it first.
- **Not done**: the 1.5.0 text inside `docs/DECISIONS.md` entries that say "1.5.0" as the version a change was made in (those are history, not stale status).
- **Not tested**: that a stray old login item entry disappears (see the first report).
