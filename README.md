# Telekin

A macOS menu bar app that turns input from Joy-Cons into actions on the Mac: key combinations, mouse clicks, mouse movement, scrolling and Mission Control.
First use: F12 for dictation in Claude Code from a button, so work doesn't need keyboard or mouse.
Bo sets up every mapping himself in Settings.

Built from the spec in `spec/` (vault folder `200 Activities/Developer/Telekin/Spec/`: `Telekin - Spec.allium`, `Telekin - UI.yaml`, vault commit `1b6857c`).
Plan and tasks: `tasks/plan.md`, `tasks/todo.md`.

## Status

Built and compiled for the 1b6857c spec (rename to input recording, `tap_only`, `fn`, key menu, idle sleep, the new Settings window); **not yet tried by Bo** on the real Joy-Con and screen. To check by hand: the Settings window (layers, rows, all menus, the recording sheet, follow_row, shortcuts), recording ⌥⇥ and ⌘⇥ as an action key, and an idle Joy-Con disconnecting after about 15 minutes.

Before that, the previous build worked with the right Joy-Con, tested by Bo on 2026-10-11: key combinations (dictation with F12, Return), mouse move, click and drag, scroll, Mission Control, chains with modifiers and taps, input recording, dead zone, open at login, removing a device type, releasing everything on quit, Home LED off.

Open:
- Left Joy-Con: works (Bo, 2026-10-13: connect, calibration, the mirrored mappings); not every button tested one by one.

## Commands

```sh
make test      # unit tests (Swift Testing)
make app       # build and sign build/Telekin.app
make run       # run the built app, log to build/app.log
make install   # copy into /Applications and start it
make stop      # quit the running app
```

Debug builds only (`swift build`, then `.build/out/Products/Debug/Telekin --snapshot <dir>`): writes a PNG per preview state, light and dark, and quits. The app draws its own windows, so no Screen Recording permission is needed. The code sits in `#if DEBUG`; `make app` and `make install` build release and leave it out.

Signing needs Bo's Apple Development certificate (Personal Team in Xcode) and Apple's WWDR G3 intermediate in the keychain, see `experiments/joycon-f12`.

## Entscheidungen

- Action key recording uses an active event tap (`KeyRecording`) while the accent field "Type Shortcut…" is shown, so ⌘⇥, ⌥⇥ and ⌘Space are taken and never reach the system. It needs the Accessibility grant; without it only keys the window itself receives can be recorded (the field says so). Esc and a click anywhere cancel. Telekin's own output events pass the same tap, so pressing a mapped Joy-Con button while recording would record that key; accepted.
- macOS sets the fn flag on arrow, navigation and function keys by itself. Recording drops `fn` for those keys; choosing `fn` in the key menu keeps it. `KeyCombo` still stores the virtual key code and a display label; the spec's `key: String` is the label's key part. `settings.json` stays at version 1 (`fn` is an additive value).
- The key menu (DD-15) offers what recording can't take: Esc, F1–F20, special and navigation keys from a fixed catalogue, letters, digits and punctuation from the current keyboard layout (`UCKeyTranslate`, physical key codes). Media keys are out.
- An idle Joy-Con goes back to simple report mode after 2 minutes without input (a code constant; the spec says the setting comes later). It then reports only on change, so macOS counts it idle and disconnects it after its own ~15 minutes. The first input after that wakes it back into full mode and is itself lost.
- The permission explanation is the yellow banner on the device page (and the Accessibility line on General), shown for as long as the grant is missing; it replaces the dismissible prompt.
- Layers (sections per modifier set), their order and the row order are a pure function in `TelekinCore` (`KnownDeviceType.layers`); the views only draw it. `tap_only`, duplicates and chain descriptions are core functions too.
- The input recording sheet is a SwiftUI sheet: Esc dismisses it (cancel reason escape), the Cancel button ends it with reason button. "+" starts a recording when the controller is connected; cancelling it removes the new row again, "Set Manually" keeps it. The UI keeps that distinction in `Store.addedForRecording`.
- One `#Preview` per state listed in `UI.yaml` (`Previews.swift`), light and dark side by side. Open menus are checked by hand.

- Swift package with a pure core (`TelekinCore`: the spec's rules and the Joy-Con decoding) and a thin app shell (`Telekin`: IOKit, CGEvent, AppKit, SwiftUI); tests only on the core.
- Explicit `main()` in `main.swift` with a hand-built `NSApplication`, no `@main` and no SwiftUI `App`; SwiftUI only inside the Settings window.
- Joy-Cons are read through raw HID (IOKit), not GameController: GameController hides R, ZR and the stick click of a single Joy-Con. No Input Monitoring needed.
- The app always puts a Joy-Con into full report mode `0x30` (subcommand `0x03`) on connect and whenever it falls back to simple mode `0x3F`: only full mode has analog stick values, which the dead zone and "faster the further it is pushed" need. Likely costs some battery on the Joy-Con (unmeasured).
- Stick values are scaled with the Joy-Con's factory calibration (SPI flash, read on connect); Bo's right stick sits at 2218/1898 instead of the nominal 2048/2048.
- Dead zone: radial. A pressed stick is released only 5 points inside the dead zone, and keeps its direction until the other axis is 25 % stronger; without that, it flickered every report (~11 ms) at both boundaries.
- Settings live in `~/Library/Application Support/Telekin/settings.json`, written atomically after every change. A file that can't be read (broken JSON, unknown field, unknown version) is moved aside as `settings.broken-<timestamp>.json` and reported in Settings; the app starts empty instead of overwriting it.
- The permission is probed every 2 s by creating an active event tap (needs the Accessibility grant), not with `CGPreflightPostEventAccess`, which can answer stale. "Open Accessibility Settings" first calls `CGRequestPostEventAccess`, so Telekin already appears in the list and only needs switching on.
- Mouse movement and scrolling run on a 60 Hz timer while a continuous action is active; speed grows with the square of the stick deflection (precise near the centre), up to 1600 points per second at full deflection (about a screen width per second). Clicks pressed close together count up, so double clicks work; a held button turns movement into drag events.
- Mission Control opens `/System/Applications/Mission Control.app` through `NSWorkspace`, so it works whatever its keyboard shortcut is.
- While a chain is detected, the stick counts only beyond 50 % (or the dead zone, if higher): clicking the stick wobbles it past the normal 15 %, which would put a direction into the chain.
- Inputs are listed in Bo's order: shoulder buttons (ZR, R, SL, SR), face buttons by position (top, left, right, bottom: X, Y, A, B; on the left Up, Left, Right, Down), + and Home, stick press, stick directions (same positional order), free stick.
- The Home LED of the right Joy-Con is switched off (subcommand `0x38`) 0.3, 1 and 5 s after every connect, since a single send can get lost and macOS switches it on around connecting (see `experiments/joycon-f12`).
- Icons from Bo in `Resources/`. The app icon is rendered from `telekin-icon-fullbleed.svg` by `tools/makeicon.swift` (NSImage, `iconutil`, no extra tool), which adds the margin and rounded corners of `telekin-icon.svg` itself: NSImage draws that file's clip path wrongly. The menu bar icon is `telekin-menubar.svg` as a template image.
- Detection warns about a dropped free stick live, while the chain is still held: the overlay closes as soon as everything is released, so a warning shown only at the end would never be seen.
