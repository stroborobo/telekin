---
type: report
description: "Telekin is version 1.0 (build number = commit count), has an ISC license, copyright and a current README; a migrated settings file is now written as version 2 at once."
created: 2026-10-26T22:17:02+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 8b1e75c41e11e48697694703b24776ac5f8f6972
agent: claude/claude-sonnet-5-5
---

# Result

Version 1.0 with an automatic build number, copyright, license and README are in; one of the two bugs is fixed, the other could not be checked without real keystrokes. Follows `2026-10-25 0110 build build - hid seize blocks reader and resumes.md`. 173 tests green, `make app` builds; nothing installed (yours). No probe instance was started in this run.

| Point | Commit message | Result |
|---|---|---|
| 1, 2 Version, copyright | `feat(app): version 1.0 with the commit count as build number and copyright` | `Info.plist`: 1.0 and `NSHumanReadableCopyright` "© 2026 Bo". The `Makefile` writes `CFBundleVersion` (`git rev-list --count HEAD`) into the bundle's copy with `plutil`; a stamp file `build/build-number` changes only with the count, so a second `make app` does not sign again (checked). Bundle shows 1.0 / 127 at this HEAD. |
| 3 License | `docs(readme): status, sources and ISC license` | `LICENSE` (ISC, © 2026 Bo), README "License" and "Sources" sections. |
| 4 Comments | `docs(app): name dekuNukem's protocol notes as the source` | Three comments in `JoyConHID.swift` and one in `tools/hidprobe.swift` no longer name hid-nintendo; they cite dekuNukem's notes. README Sources line says: cross-checked with hid-nintendo and SDL, no third-party code. |
| 5a Migration | `fix(core): write a migrated settings file at once` | Still existed (`SettingsFile.load` only wrote with the next save). Test `aMigratedFileIsWrittenAsVersionTwoAtOnce` failed first, passes now. Tested with temporary files, not with Bo's file. Bo's `settings.json` will become version 2 the first time the new build starts; `settings.v1.json` backup is made before as before. If the write fails, the next save does it (no visible error; the data is in memory and the backup exists). |
| 5b ⌥⇥ recording | `chore(probe): hid-level tap patch for recording option-tab` | **Not checked, still unknown.** Reproducing needs real ⌥⇥ keystrokes, and I must not generate global key events while Bo works. Code state: `KeyRecording` uses an active session event tap (`.cgSessionEventTap`, head insert) on keyDown. The plan (`tasks/plan.md`, risk table) already named the fallback: tap at `.cghidEventTap`. Options below. |
| 6 README | `docs(readme): status, sources and ISC license`, `docs(readme): do not claim device tests that are not recorded` | Status rewritten (works / tested by Bo / never tested); the "himself" pronoun is gone ("You set up every mapping yourself"). |
| 7 History check | none | Findings below. History not touched. |

## About panel

Not rendered. A standard About panel shows "Version 1.0 (127)" from these two keys; the bundle values were read back with `plutil`. A real check would need the app started, and the installed Telekin already owns the Joy-Cons and Bo is at the computer.

## 5b: options for ⌥⇥ and ⌥⇧⇥

- A (smallest, no new permission): move the tap from `.cgSessionEventTap` to `.cghidEventTap`. Same Accessibility grant, still the one existing tap. Patch: `probe/key-recording-hid-tap.patch`, not applied. Needs Bo to press ⌥⇥ and ⌥⇧⇥ once with the field "Type Shortcut…" showing. Whether it works is unknown (inferred only: HID-level taps see keys before the session level).
- B: if A fails, the keys are taken by something earlier than any tap (a symbolic hotkey inside the WindowServer, or a global hotkey of another app that registers with Carbon). Then only seizing the keyboard at HID level (Input Monitoring plus a seize, like Karabiner) would catch them, which is a new permission and a much bigger thing: not built. The spec says "if technically possible"; ask Bo to accept the limit.
- Also possible: find out what takes ⌥⇥ on Bo's Mac (System Settings → Keyboard Shortcuts, or an app). Switching that off lets the current code work.

## History check (7): findings only

- Author in all 127 commits: "Bo <bo@kbct.de>". The e-mail is public-visible once the repo is. Bundle id `de.kbct.autoforge.telekin` shows the domain too.
- `.claude/settings.json` (in HEAD and history since `1ac1a3b`): path `/Users/bo/src/stroborobo/agent-skills`, i.e. the user name and layout.
- `.claude/rules/autoforge.md`, `.claude/rules/forge.md` (older): the vault name "Braindump" and its iCloud path `~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Braindump`.
- `README.md`, `tasks/*.md`, `reports/*.md`: vault folder `200 Activities/Developer/Telekin/Spec/`, vault commit hashes, "result to the vault" tasks; `spec/` is a vault snapshot by design.
- `README.md` line 61: Bo's stick calibration centre (2218/1898); `reports/` earlier ones mention the path `~/Library/Application Support/Telekin/` (no contents). Reports 2026-10-14 observations (idle disconnect times) are personal usage data, harmless.
- `reports/2026-10-25 0101 build build - hid seize not run, no joy-con connected.md` contains the two Bluetooth addresses of Bo's Joy-Cons (`64:B5:C6:…`). That is mine from the last run; I did not change it ("done is final", the vault may hold a copy). It is in history since `0533eee`.
- `probe/lazy-rows-follow-row.patch` header line contains "Bo (bo@kbct.de)".
- No settings contents, no other person's name, no serial numbers, no passwords or tokens found (searched tracked files and all commits for names, e-mails, MAC addresses, `/Users/`, vault words, serial/UUID words, deleted files). Not searched: the vault itself; images in `Resources/` for metadata.

# Spec proposals

None.

# Questions

## Try the HID-level tap for ⌥⇥?
From: spec `ActionKeyRecordingTakesAnyCombination`. See 5b.
- [ ] A: Bo tests ⌥⇥/⌥⇧⇥ with the current build; if it fails, apply `probe/key-recording-hid-tap.patch` and test again
- [ ] B: accept the limit and note it in the spec

## History: rewrite or leave?
From: the history check. Needs Bo's decision, nothing was rewritten.
- [ ] A: leave as is (e-mail, user name path, vault name)
- [ ] B: scrub before publishing (Bluetooth addresses in the 0101 report, `.claude/settings.json` path, e-mail via a fresh repository or filter)

# Worth checking

- The copyright holder is "Bo" as in git `user.name`; Bo may want the full name.
- ISC "The author" wording is the standard text; holder line "Copyright (c) 2026 Bo".
- Build number is the commit count at build time: building from a dirty tree or a shallow clone gives a different number; builds without `git` fail at the stamp rule.
- The migration write uses `try?`: a failed write is silent until the next save. Chosen over blocking startup; it can be made loud if wanted.
- README "Status": which parts Bo tested comes from the earlier README text and reports, nothing newly asserted; the "Entscheidungen" heading is still German.
