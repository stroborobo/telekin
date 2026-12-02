# Telekin

Telekin is a macOS menu bar app that turns the buttons and sticks of a Joy-Con or gamepad into actions on the Mac: key
combinations, mouse clicks, mouse movement, scrolling and Mission Control. You set up every mapping yourself in
Settings, per controller and, if you want, per app.

It is for people who want to drive the Mac from a controller (dictation from a button, scrolling from the couch)
without a keyboard or mouse in reach.

This is a personal project. Its author uses it every day; there is no support and no promise that it works for you.

## Tested devices

- Joy-Con (L) and Joy-Con (R), each alone, over Bluetooth
- Xbox Elite Series 2 controller
- Other gamepads that macOS exposes through GameController: **untested**

## What it does to your Mac

- It sends synthetic key, mouse and scroll events (as if you had typed or moved the mouse).
- It reads Joy-Cons directly over HID (without taking them exclusively) and gamepads through GameController.
- It registers itself as a login item only if you switch "Open at login" on.
- It writes these files, and nothing else outside its own app bundle:
  - `~/Library/Application Support/Telekin/settings.json` and its backups (`settings.broken-*.json` when a file could
    not be read, `settings.v1.json` to `settings.v4.json` when an older file was migrated)
  - `~/Library/Logs/Telekin/battery.log`, a battery diagnostics log that **grows without a limit**
  - `~/Library/Caches/Telekin/gamepad-labels.json`, what a gamepad described last
  - `~/Library/Preferences/de.kbct.telekin.plist`, the system's preferences file of the app (one flag, whether it has
    started before, and the window positions macOS saves)
- After every connect and every report mode change it switches the right Joy-Con's Home LED off. That is not a setting.
- The system log (subsystem `de.kbct.telekin`) records connections and modes. What you mapped and which app is in
  front is logged only as a private value, which the system log stores redacted.

## Permissions

- **Accessibility**: needed to send events. Telekin checks the grant every 2 seconds by trying to create an event tap
  (`Sources/Telekin/Edge/Permission.swift`); the tap is thrown away at once and sees no events.
- **Bluetooth**: needed to read the battery level of gamepads.
- Whether macOS lists Telekin under Input Monitoring is untested.

## Requirements

- To build: git (the build number is the commit count, from `git rev-list`), so build from a clone, not from a
  source archive; the Xcode command line tools; and Xcode 26 or later (Swift 6 toolchain; the connection overlay uses the macOS 26 glass API, behind
  `#available`). Built and tested here with Xcode 27.2 on macOS 27.2; Xcode 26 itself is untested.
- To run: macOS 14 or later (`Package.swift`). The glass overlay look needs macOS 26; older systems get a plain one.
- Signing: an Apple Development certificate (a free Personal Team in Xcode is enough) keeps the Accessibility grant
  across rebuilds. Without one the build is signed ad hoc and the grant has to be renewed after each rebuild.

## Build, install, run, test

```sh
make test      # unit tests (Swift Testing)
make check     # the architecture rules (tools/check.swift)
make app       # build and sign build/Telekin.app
make run       # run build/Telekin.app, log to build/app.log
make install   # copy to /Applications/Telekin.app and start it
make stop      # quit the running app
make clean     # remove build/ and .build/
```

`make app SIGN_IDENTITY="Some Certificate"` signs with another identity (a part of the certificate's name is enough).
With more than one "Apple Development" certificate in the keychain `codesign` stops as ambiguous: pass the full name
as `security find-identity -v -p codesigning` prints it, for example `SIGN_IDENTITY="Apple Development: Jane Doe (ABCDE12345)"`.
On first start, grant Accessibility in System Settings > Privacy & Security > Accessibility.

## How this repo came about

AI coding agents built Telekin from the specification in `spec/`. The folders and files you see besides the code:

- `spec/`: the specification snapshot the agents worked from (read-only)
- `reports/`: one report per agent run, with what was done, measured and decided
- `probe/`: measurements and experiments that are not meant to run elsewhere
- `tasks/`: the plan and task list of the last run
- `.claude/` and `CLAUDE.md`: the agents' working rules
- `docs/DECISIONS.md`: the decision log and the per-version notes

This version was built from spec 1.8.1, source commit `0b5e87dcadb37d64beba0c8bc86c8e72a1d88d1b` (the app is version 1.8.1). That commit belongs
to the separate repository the spec is written in, not to this one; `spec/SOURCE.md` names it too.

## Credits

The Joy-Con protocol (report formats, subcommands, button bits, calibration) comes from dekuNukem's reverse-engineering
notes, [Nintendo_Switch_Reverse_Engineering](https://github.com/dekuNukem/Nintendo_Switch_Reverse_Engineering), cross-checked
with the Linux `hid-nintendo` driver and SDL. No code was copied. The drawings of the controllers and the app icon were
made for this project.

## Trademarks

Nintendo, Joy-Con and Xbox are trademarks of their owners. Telekin is not affiliated with, endorsed by or sponsored by
them.

## License

ISC. See `LICENSE`.
