# Telekin 1.5.1: fixes before the first public release

A review read the whole repo before it goes public. This file lists what
to change. It adds no feature and no setting: where a fix would need a
new setting, document the behaviour instead. Line numbers are from commit
`d34d838`.

Not part of this run: the git history (no rewrite, no remote, no push),
the author's name and e-mail (they stay), and the folders `reports/`,
`tasks/`, `probe/`, `spec/`, `.claude/`, `CLAUDE.md`, `.autoforge.json`
(they stay; the README explains them).

## Settings file (Core)

1. A settings file that exists but can't be read is never overwritten
   (spec: the comment above `KnownApp`). Today `SettingsFile.swift:40`
   takes every read error for a missing file, and a failed move-aside
   (`:77`) also starts empty; the next change then saves over the
   original (`Store.swift:109`). Tests: an existing unreadable file, a
   failed move-aside, and that no save happens afterwards.
2. The unknown-field check compares arrays by position, but a set of
   modifiers is written in a changing order (`SettingsFile.swift:148`,
   `Model.swift:89`). A file from before 1.5.0 whose mapping has a
   gamepad stick direction and a button as modifiers is moved aside on
   some launches. Make the check independent of that order, and write
   modifier sets in a stable order. Test with such a file.
3. The loader accepts a device type listed twice, duplicate mapping ids
   and a negative dead zone (`SettingsFile.swift:46`). Reject the first
   two like an app listed twice; clamp the dead zone at both ends.
4. A file that spells out a default (`"extraModifiers": []`,
   `"family": "joyCon"`) counts as an unknown field and is moved aside
   (`SettingsFile.swift:153`). Accept it.

## Core, small

5. `ActionEvents.swift:174`: a button-up uses the click count of the
   last click even when that was another button.
6. `JoyConDecoder.swift:102`: clamp the battery level like the gamepad's.
7. Remove work that is thrown away: `ActionEvents.swift:181` (mouse
   speed computed for scroll streams), `Layers.swift:18` (redundant
   branch).
8. `Model.swift:325`: the doc line about the recording overlay belongs
   to `recordingDropsStick`.

## Shell

9. Every controller press writes the whole mapping (key combination,
   and the app's bundle identifier for an app's mapping) to the unified
   log as public (`AppDelegate.swift:40`, `Log.swift:17`; the Core's
   logs too, `JoyConHID.swift:155`). Keep what is needed to diagnose
   connections and modes public; what the user mapped and which app is
   in front must not be persisted in the system log in a release build.
10. On a Joy-Con disconnect the stick values stay (`JoyConHID.swift:142`);
    the gamepad adapter zeroes them (`GamepadInput.swift:80`). Zero them
    for the Joy-Con as well.
11. `KeyRecording` has no `deinit` that stops the tap; `JoyConHID` frees
    a device's buffer while the HID input callback is still registered
    (`:25`). Close both.
12. `Store.swift:111`: the "could not be saved" message stays after a
    later save succeeded. Clear it.
13. The tests of the settings window's cursor fix
    (`SettingsCursorTests.swift`) only test the condition. Add a test
    that drives `SettingsHostingView.cursorUpdate` itself: skipped when
    the window is key and the arrow is current, passed to `super`
    otherwise.

## Names and comments

14. Bundle identifier: `de.kbct.autoforge.telekin` becomes
    `de.kbct.telekin` everywhere (`Info.plist`, `Makefile`,
    `Apps.swift:9`, `LiveCheck.swift:17`; the probe app and the drag
    type follow: `de.kbct.telekin.probe`, `de.kbct.telekin.mapping-row`).
    Say in the report what the installed app loses with the change (the
    Accessibility grant, the login item, anything in UserDefaults) and
    what has to be done once after installing.
15. Comments explain why, without history and without the process:
    remove the author's name, report numbers, measuring dates and
    design-decision numbers from comments in `Sources/` and `Tests/`
    (found in `AppDelegate.swift:18`, `JoyConHID.swift:137`,
    `StatusMenu.swift:37`, `SettingsView.swift:235`, `Snapshots.swift`,
    `PointerProbe.swift`, `LiveCheck.swift`, `SimpleMode.swift:15`,
    `ViewChange.swift:5`, `Model.swift:66`). Keep the reason each
    comment gives.
16. `JoyConDecoder.swift:29` points to `experiments/joycon-f12`, which
    is not in this repo, and calls the left side unverified although
    `SimpleMode.swift:15` says it was measured. Make both true.
17. Preview and test data name neutral apps (Finder, Safari, Terminal,
    Notes) instead of the author's.
18. Replace the two Bluetooth addresses in
    `reports/2026-10-25 0101 build build - hid seize not run, no joy-con connected.md`
    (line 16) with placeholders. This is the only report to edit.

## Build and README

19. Signing: `make app`, `install`, `run` and the probe sign with
    "Apple Development" and fail without that certificate. Take the
    identity from a variable; when the certificate is missing, sign ad
    hoc and say in one line that the Accessibility grant then has to be
    renewed after each rebuild.
20. Rewrite `README.md` for a stranger, in English, short:
    - what Telekin is and for whom; a personal project, used daily by
      its author, no support promised
    - tested devices: Joy-Con (L) and (R), Xbox Elite 2; other gamepads
      through GameController untested
    - what it does to the Mac: sends synthetic key, mouse and scroll
      events; a login item if switched on; the files it writes
      (`~/Library/Application Support/Telekin/settings.json` and its
      backups, `~/Library/Logs/Telekin/battery.log`, which grows
      without a limit, `~/Library/Caches/Telekin/gamepad-labels.json`);
      it switches the right Joy-Con's Home LED off after each connect
      and mode change, and that is not a setting
    - permissions, in one place: Accessibility, Bluetooth; how Telekin
      checks the grant (an event tap created every 2 s, `Permission.swift`).
      Whether macOS lists Telekin under Input Monitoring is untested:
      say so
    - requirements: the macOS and Xcode versions the build really needs
      (`Package.swift` says macOS 14, the overlay uses macOS 26 API)
    - build, install, run, test: the commands, with the paths the
      Makefile really uses
    - how the repo came about, one short section: built by AI coding
      agents from the spec in `spec/`; `reports/` holds each run's
      report, `probe/` measurements and experiments that are not meant
      to run elsewhere, `tasks/` the first plan, `.claude/` and
      `CLAUDE.md` the agents' rules
    - credits: the Joy-Con protocol from dekuNukem's reverse-engineering
      notes, no code copied; the drawings of the controllers and the
      icon were made for this project
    - trademarks: Nintendo, Joy-Con and Xbox belong to their owners;
      Telekin is not affiliated with them
    - licence
    Move the decision log and the per-version notes out of the README
    into `docs/DECISIONS.md`, unchanged in content, in English.

## Report

Name what you did not do and why. Two points only to look at, not to
change: whether `Permission.swift` can check the grant without creating
a tap, and whether a full diagonal on the Joy-Con really moves faster
than the stated maximum (`StickReader.swift:20`).
