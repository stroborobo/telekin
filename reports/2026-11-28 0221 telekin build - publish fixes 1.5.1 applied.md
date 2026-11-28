---
type: report
description: "Telekin 1.5.1: an unreadable settings file is never overwritten, settings files with reordered modifiers or spelled-out defaults load, the bundle id is now de.kbct.telekin, and the README is rewritten for a stranger."
created: 2026-11-28T02:21:31+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 26b67713a79e7cbc9bd29a74691bb5191315ec2d
agent: claude/claude-sonnet-5-5
---

# Result

An unreadable settings file is never overwritten any more, a settings file whose modifiers came in another order loads, the bundle id is `de.kbct.telekin`, and the README is rewritten for a stranger.

All 20 fixes of `spec/files/Telekin - Publish fixes.md` are done; no feature and no setting was added. `make test` passes (496 core tests, 29 shell tests), `make check` holds, `make app` builds and signs both with the certificate and ad hoc. Not run: `make probe-ui`, `make live-check`, the app on a real controller (they take focus or need hardware).

| Fix | What changed | Where |
|---|---|---|
| 1 | `load()` tells a missing file from an unreadable one. Unreadable: moved aside. Move fails: `Loaded.canSave` is false and the Store never saves. Tests: unreadable file, failed move-aside, no save afterwards. | `SettingsFile.swift`, `Store.swift`, `StorageTests`, `HiddenWindowTests` |
| 2 | The unknown-field check matches array elements with any re-encoded element, not by position. A mapping's modifier set is written in a stable order (sorted by its JSON). Test: every rotation of a mapping's modifiers (stick direction + two buttons), and byte-identical writes. | `SettingsFile.swift`, `Model.swift` (`Mapping.encode`) |
| 3 | A device type listed twice and a mapping id listed twice (file-wide) are rejected like an app listed twice; the dead zone is clamped at 0 and at the maximum. | `SettingsFile.swift` |
| 4 | `"extraModifiers": []` and `"family": "joyCon"` are accepted. | `SettingsFile.swift` |
| 5 | A button-up carries the click count its own press had (per button). | `ActionEvents.swift` |
| 6 | Joy-Con battery level clamped to 8 (100 %). | `JoyConDecoder.swift` |
| 7 | Mouse speed is computed only for mouse-move streams; the redundant branch in `chainDescription` is gone. | `ActionEvents.swift`, `Layers.swift` |
| 8 | The doc line sits on `recordingDropsStick`. | `Model.swift` |
| 9 | `log(_:private:)`: the mapping and the app's identifier go to the system log as a private value; the case name stays public. Core logs (`JoyConHID.swift:155`) hold no mapping or app, so they stay public. | `Log.swift`, `AppDelegate.swift` |
| 10 | A Joy-Con disconnect sends a zero stick event first, like the gamepad. | `JoyConHID.swift` |
| 11 | `KeyRecording.deinit` stops the tap; `JoyConHID.Device.deinit` removes the input callback before freeing the buffer. | `KeyRecording.swift`, `JoyConHID.swift` |
| 12 | The "could not be saved" message clears after a later save works. Test with a read-only folder. | `Store.swift`, `HiddenWindowTests` |
| 13 | `SettingsHostingView.cursorUpdate` is tested itself, through three overridable seams (`windowIsKey`, `currentCursor`, `passCursorUpdateOn`). The class is no longer `final`. | `SettingsView.swift`, `SettingsCursorTests` |
| 14 | Bundle id `de.kbct.telekin` (`Info.plist`, `Makefile`, `Apps.swift`, `LiveCheck.swift`; probe `de.kbct.telekin.probe`, drag type `de.kbct.telekin.mapping-row`). See below. | |
| 15 | Author's name, report numbers, measuring dates and design-decision numbers removed from comments in `Sources/` and `Tests/` (also `Makefile` and `tools/`). The reasons stay. | many |
| 16 | `JoyConDecoder` no longer points to a folder outside the repo; it says the right side's full report and both sides' simple reports were checked on real Joy-Cons, the left full report follows the notes. `SimpleMode` says both sides were measured. | `JoyConDecoder.swift`, `SimpleMode.swift` |
| 17 | Sample and test apps are Mail, Notes, Calendar (known) and Finder, Safari, Terminal, TextEdit (running). | `Previews.swift`, tests |
| 18 | The two Bluetooth addresses in the one report are placeholders. | `reports/2026-10-25 0101 …` |
| 19 | `SIGN_IDENTITY` (default `Apple Development`); with no matching certificate `make app`/`install`/`run`/`probe-app` sign ad hoc and print one line about the Accessibility grant. | `Makefile` |
| 20 | `README.md` rewritten (English, short, all listed points). The decision log and per-version notes moved to `docs/DECISIONS.md`. | `README.md`, `docs/DECISIONS.md` |

## What the bundle id change costs the installed app (fix 14)

macOS keys these by bundle id, so a build with `de.kbct.telekin` is a new app to it. Read from the code, not tried:

- **Accessibility grant**: lost. After `make install`, switch Telekin on again in System Settings > Privacy & Security > Accessibility (the old entry may stay as a stale line to remove).
- **Bluetooth permission**: lost, macOS asks again at the first gamepad battery read.
- **Login item**: the old registration belonged to the old id; "Open at login" shows off and has to be switched on again. Whether macOS removes the old entry in System Settings > Login Items is untested.
- **UserDefaults**: the old domain is not read. It holds only `launchedBefore` (so the first-start flow runs once more) and the system's window-frame autosaves.
- **Kept**: the settings file, backups, battery log and label cache (their paths use the name `Telekin`, not the id).
- The system log subsystem changes to the new id.

Once after installing: quit the old Telekin, `make install`, grant Accessibility again, switch "Open at login" on again if wanted.

# Spec proposals

## Spec comment for the settings file's order independence
- Where: `Telekin - Spec.allium`, the comment above `KnownApp`
- Proposal: add that a file's order of modifiers is not meaningful, and that explicit defaults (`family` "joyCon", an empty `extraModifiers`) are valid.
- Reason: fixes 2 and 4 made the loader accept both; the spec says only "unknown field".

## Mapping ids are unique in the whole file
- Where: `Telekin - Spec.allium`, settings file rules
- Proposal: state it. Fix 3 says "duplicate mapping ids" without saying whether per device type or per file; the loader checks per file.
- Reason: the ids are global keys for rows in Settings (`follow_row`, drops).

# Questions

## Is the left Joy-Con's full report layout measured?
From: fix 16. `SimpleMode.swift` says both sides' simple reports were measured; nothing in `probe/` or `reports/` shows the left side's full report (0x30) layout measured.
- [ ] A: it was measured; then `JoyConDecoder.swift` can drop "not measured separately"
- [ ] B: it was not; the comment stays as written

# Worth checking

- **Not done, on purpose**: git history (no rewrite, remote or push), the author's name and e-mail, `reports/` (except fix 18), `tasks/` (only replaced), `probe/`, `spec/`, `.claude/`, `CLAUDE.md`, `.autoforge.json`. Old reports still name the old bundle id and the author's apps; they stay as records.
- **Decision (open point)**: fix 1 uses an extra field `Loaded.canSave` instead of an error type, the smallest change that keeps `load()`'s signature.
- **Decision**: a file that exists but can't be read (permissions) is treated like a broken file: moved aside first, and only if that fails is saving blocked. This keeps "never overwritten" (the original is kept under the new name).
- **Decision**: duplicate mapping ids are checked file-wide. One existing test fixture used the same ids on three device types; it now uses distinct ones.
- **Decision**: fix 9 uses a private value in every build, not only release: simpler, and the output on stdout (`make run`) stays complete.
- **Decision**: in `docs/DECISIONS.md` the one bundle id mention (the drag type) was updated to the new id; everything else is unchanged. It still contains the author's first name, which the task says stays.
- **Decision**: sample app names beyond the four listed (Mail, Calendar, TextEdit) because the previews need seven distinct apps.
- **Decision**: `tasks/plan.md` and `tasks/todo.md` were overwritten although the old `todo.md` had task headings without a done mark (tasks 6 to 20). Every one of them has a report in `reports/` and a commit, so they were built; the old files are in git history.
- **Not tested**: Xcode 26 (README says "26 or later", built only with 27.2); the unregister-on-id-change behaviour of the login item; the README's claim that older macOS gets a plain overlay (read from the `#available` branch only).
- **Look only: can `Permission.swift` check the grant without creating a tap?** `AXIsProcessTrusted()` and `CGPreflightPostEventAccess()` need no tap. The code comment says the latter "can answer stale", and `LiveCheck` logs both. Not compared against the tap's answer on a real grant change; not changed.
- **Look only: does a full diagonal move faster than the stated maximum?** Yes, by calculation: `StickReading.read` clamps only the magnitude used for the dead zone, then scales the vector components by it, so a raw input of (1, 1) gives a vector of (1, 1); `StickCurve.velocity` clamps its own magnitude to 1 and multiplies the components, giving (1600, 1600) points per second, about 2263 along the diagonal, against `mouseSpeed` 1600. Whether the Joy-Con's calibrated stick reaches such a corner is untested; not changed.
