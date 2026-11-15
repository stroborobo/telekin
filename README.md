# Telekin

A macOS menu bar app that turns input from Joy-Cons into actions on the Mac: key combinations, mouse clicks, mouse movement, scrolling and Mission Control.
First use: F12 for dictation in Claude Code from a button, so work doesn't need keyboard or mouse.
You set up every mapping yourself in Settings.

Built from the spec in `spec/` (vault folder `200 Activities/Developer/Telekin/Spec/`: `Telekin - Spec.allium`, `Telekin - UI.yaml`, vault commit `087a1ed`; later spec 1.1.0, source commit `c61378d`; spec 1.1.1, source commit `32ea3e5`; spec 1.1.2, source commit `9dea672`; spec 1.2.0, source commit `dbe3c3a`).
Plan and tasks: `tasks/plan.md`, `tasks/todo.md`.

## Status

Version 1.2.0 (the build number is the commit count), 248 unit tests green. The gamepad support (1.2.0) has never run: no gamepad was at hand. Not published yet.

**Works, tested by Bo on the real Joy-Cons:**
- Right Joy-Con (2026-10-11): key combinations (dictation with F12, Return), mouse move, click and drag, scroll, Mission Control, chains with modifiers and taps, input recording, dead zone, open at login, removing a device type, releasing everything on quit, Home LED off.
- Left Joy-Con (2026-10-13): connect, calibration, the mirrored mappings; not every button one by one.
- Later spec changes (stick mode, keys as characters, keycap menus, one window chrome, the fixed sidebar) are built and unit-tested; what was not tried on the device is listed below.

**Never tested on the real device:**
- Waking a sleeping Joy-Con (the first press must count, the stick settles after full mode is back).
- Switching Stick Mode live.
- A character shortcut like ⌘[ recorded and sent on a second keyboard layout.
- Recording ⌥⇥ and ⌥⇧⇥: they may still switch windows instead of being recorded (see `probe/key-recording-hid-tap.patch`).

- The 1.1.1 battery overlay look (system-pill size, glass, Joy-Con icon, wait after a connect) is built and measured from `screencapture`s of the real panel; Bo accepts it live next to the system pill . The 1.1.0 battery overlay (position under the status items, the skip of the first full report, the simple-mode read after connect) is built and unit-tested; snapshots checked in light and dark; not tried on a real Joy-Con.

**Observed 2026-10-14:** an idle right Joy-Con was disconnected after 903 s in simple mode (last input 13:29:00, simple mode 13:31:01, `disconnected` 13:46:04 in the system log). Telekin logs no disconnect of its own, so macOS did it; the idle counter itself is not logged.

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
- macOS sets the fn flag on arrow, navigation and function keys by itself. Recording drops `fn` for those keys (also in the spec's guarantee now); choosing `fn` in a modifier menu keeps it.
- The key menu offers what recording can't take: Esc, F1–F20, special and navigation keys from a fixed catalogue (named keys, one physical key on every layout), and letters, digits and punctuation as characters read from the current keyboard layout (`UCKeyTranslate`). Media keys are out.
- A key combination is stored as modifiers and a key: a character (upper case) or a named key. Sending finds the key that types the character on the current layout: base layer first, then Shift, then Option, which are added to the modifiers (German `[` is Option+5, `/` is Shift+7); a character no layer types is not sent and logged. Layout check on 2026-10-14 (US, German, French, Dvorak, read without switching): Z is key 6, 16, 13, 44, so stored key codes would have broken across layouts. Settings version 2; a version 1 file is migrated on load (named keys by key code, characters from the old label) and copied to `settings.v1.json` first.
- A key combo goes out like a keyboard sends it (`KeyStroke.events`): modifiers as own `flagsChanged` events (fn, control, option, shift, command), then the key; release is the key, then the modifiers in reverse. A held input holds its modifiers, so release-driven switchers (Claude Desktop session overlay, ⌃⇥, ⌘⇥) stay open until release. Every event carries the marker. Not handled (spec silent): a modifier held on a real keyboard at the same time, and two held inputs sharing a modifier (the first release sends its up).
- Telekin's own key events carry a marker (`eventSourceUserData`), and the recording tap ignores them.
- Report mode follows the stick mode (`ModeMachine`): in precise mode the full mode is held while the Joy-Con is used and for 2 minutes (`full_mode_linger`) after the last input, then simple mode, so macOS can count it idle. The next simple report wakes it: its buttons and hat-free inputs count at once, the stick is ignored until a full report confirms the mode. In simple mode it never switches to full. Home LED off 0.3 s after every mode switch Telekin triggers.
- Simple stick mode: the hat gives 8 directions. A diagonal presses at most one direction: the already held neighbour, else the vertical. The free stick is pressed for all 8. Mouse and scroll use a fixed deflection of 0.5 (half of the precise maximum) in the hat's direction. Right Joy-Con bit table measured 2026-10-14 (Y/A, SL/SR and the stick click differ from the full report), left one 2026-10-18 with `make probe` (its arrows and hat are the right side turned by half a circle).
- Chips show "Stick Press" (Title Case); the stored input name stays "Stick press", because mappings on disk identify inputs by it.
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
- Dead zone: capped at 90 % (`Config.maxDeadZonePercent`; at 100 % the stick never leaves the dead zone and every stick mapping goes silently dead), in steps of 5. A stored value above the cap is clamped to 90 when the settings file is loaded (the file is rewritten at the next save); a value between two steps stays until the slider is touched. The slider has no `step` (macOS 26 would draw a tick per step); its setter snaps to the step and VoiceOver moves by one step (`Config.snappedDeadZone`, `steppedDeadZone`).
- Settings live in `~/Library/Application Support/Telekin/settings.json`, written atomically after every change. A file that can't be read (broken JSON, unknown field, unknown version) is moved aside as `settings.broken-<timestamp>.json` and reported in Settings; the app starts empty instead of overwriting it.
- The permission is probed every 2 s by creating an active event tap (needs the Accessibility grant), not with `CGPreflightPostEventAccess`, which can answer stale. "Open Accessibility Settings" first calls `CGRequestPostEventAccess`, so Telekin already appears in the list and only needs switching on.
- Mouse movement and scrolling run on a 60 Hz timer while a continuous action is active; speed grows with the square of the stick deflection (precise near the centre), up to 1600 points per second at full deflection (about a screen width per second). Clicks pressed close together count up, so double clicks work; a held button turns movement into drag events.
- Mission Control opens `/System/Applications/Mission Control.app` through `NSWorkspace`, so it works whatever its keyboard shortcut is.
- While a chain is detected, the stick counts only beyond 50 % (or the dead zone, if higher): clicking the stick wobbles it past the normal 15 %, which would put a direction into the chain.
- Inputs are listed in Bo's order: shoulder buttons (ZR, R, SL, SR), face buttons by position (top, left, right, bottom: X, Y, A, B; on the left Up, Left, Right, Down), + and Home, stick press, stick directions (same positional order), free stick.
- The Home LED of the right Joy-Con is switched off (subcommand `0x38`) 0.3, 1 and 5 s after every connect, since a single send can get lost and macOS switches it on around connecting (see `experiments/joycon-f12`).
- Icons from Bo in `Resources/`. The app icon is rendered from `telekin-icon-fullbleed.svg` by `tools/makeicon.swift` (NSImage, `iconutil`, no extra tool), which adds the margin and rounded corners of `telekin-icon.svg` itself: NSImage draws that file's clip path wrongly. The menu bar icon is `telekin-menubar.svg` as a template image.
- `make probe` (`tools/hidprobe.swift`) logs a Joy-Con's raw input reports: report IDs, the button bytes of full mode `0x30` and simple mode `0x3F` (including the hat), and every change of them. Use it when a bit table in `SimpleMode.swift` or the full-mode decoding looks wrong. Pressing ZR toggles the Home LED.
- `make battery-probe` (`tools/batteryprobe.swift`, `DURATION=60` for longer) logs the battery byte of the full reports: level 8/6/4/2/0 and the charging bit. Read only; macOS itself shows no battery for a Joy-Con. Measured 2026-10-22 on the right Joy-Con: `0x6e`, level 6, not charging. Whether the charging bit flips and whether level 0 ever shows is untested.
- Battery log (diagnostics until a battery display is specified): `~/Library/Logs/Telekin/battery.log`, appended to only, never rotated or read. A line is `2026-11-04 12:00:00  Joy-Con (R)  level 6, charging no` (local time with seconds; the spec fixes the contents, the layout is ours) or `…  disconnected`. A line is written when a full report's level or charging flag differs from the last line of that device type, and on each disconnect; as a disconnect is always the last line before a reconnect, the first full report after each connect is logged without a connect flag (`BatteryLog` in the core). The last line is kept in memory, so the first report after an app start is logged once. Per device type, as the spec says: two Joy-Cons of one type share one comparison. A failed write goes to the app log and never stops input.
- Detection warns about a dropped free stick live, while the chain is still held: the overlay closes as soon as everything is released, so a warning shown only at the end would never be seen.
- The Settings sidebar is always visible (UI.yaml `window.sidebar.collapsible: false`): `NavigationSplitView` with a fixed `columnVisibility`, the toolbar toggle removed, and a small `NSViewRepresentable` (`SidebarLock`) that sets `canCollapse = false` on the split view item, because SwiftUI has no API against dragging the divider shut or the View menu command. The sidebar has a fixed width of 200 pt (UI.yaml `window.sidebar.resizable: false`) (`.navigationSplitViewColumnWidth(200)`), so the divider moves nothing (`probe/sidebar-probe.swift.txt`: `setPosition` to 0 and 300 leaves 200).
- The Settings window has one selection state (`SettingsView.selection`); sidebar highlight, toolbar, window title and page all read it. The initial value is `initialSelection(of:)` in the core: first connected configured type, else first configured, else first detected, else General. A selected type that disappears (detected and unplugged, removed) is replaced by the same rule. A closed window keeps its view (a new one took ~0.4 s per opening) and gets `store.settingsReopened`, which re-applies the rule to the current devices; devices connecting while the window is open do not move the selection (spec silent on both).
- Connection overlay (spec 1.1.1, `ConnectionOverlay.swift`): a 104 × 52 pt capsule in a non-activating, click-through `NSPanel` at status-bar level, centred under Telekin's own status item, 10 pt below the menu bar, kept on the screen. Public API only: SwiftUI `.glassEffect(.clear.tint(white 5 % in dark, 25 % in light mode), in: .capsule)` (`.regularMaterial` before macOS 26) plus three drawn rim layers (gradient hairlines, the dark line round the ends in dark mode only, and a faint glow, values in `UI.yaml`). Content: the Joy-Con SVG from `spec/files` centred on the left round end (copied into the bundle by the Makefile, loaded with `NSImage`; other devices get the controller symbol) and a 35 pt battery ring concentric with the right end, filled `level/8` (system red when low, else green; at 0 a red dot); no text and no VoiceOver label (DD-22, DD-23). After a connect it appears `Config.overlayConnectDelay` (4.5 s) after the first BatteryRead so the system pill goes first; a drop to 2 or 0 shows at once; a newer one replaces a pending or showing one (`OverlayLifecycle`). Debug builds: `Telekin --overlay-demo <name> <level> <light|dark> [white|black|gray|photo]` shows the real pill for 12 s, optionally over a backdrop panel; it never touches Bo's settings file.

- Game hold (spec 1.1.2, `GameWatcher.swift`, `ModeMachine.gameChanged`): while any running app has `LSApplicationCategoryType` `public.app-category.games` or `*-games` (read from `NSWorkspace.runningApplications` and each bundle's Info.plist, refreshed on launch/terminate notifications; no private API, no permission; `probe/game-category.sh` showed it works from a separate process), every connected Joy-Con is held in full mode in both stick modes. Precise: no sleep while a game runs, the linger restarts when the last game quits. Simple: full mode held, the analog stick is reduced to 8 sectors of 45° (decided, open in the spec) and fed through the usual `simpleStick`, so the fixed speed and the diagonal rule are unchanged; a pending connect battery read still happens before the way back. Not tried with World of Warcraft or a real Joy-Con.

- Gamepads (spec 1.2.0): `GamepadInput.swift` reads extended gamepads through GameController (`shouldMonitorBackgroundEvents` on, Joy-Cons skipped, never seized). Inputs are stored by GameController's element keys ("Button A", "Left Thumbstick Up"); `DeviceType.family` and `Input.stickID` are written to the settings file only for gamepads, so older files load unchanged. The names and SF Symbols come from the device (`DeviceLabels`, filled on connect; a key nobody described shows as itself, so a configured but unplugged gamepad shows keys until it connects). Sticks use `GamepadStick`, the Joy-Con's precise rules per stick with the device type's one dead zone; continuous actions read the stick of their mapping's input. The stick mode row is hidden for gamepads. Battery is percent everywhere (Joy-Con levels ×12.5): GameController's battery is polled on the 10 s tick; one with unknown state (the Elite 2) falls back to `BluetoothBattery` (Battery Service 0x180F/0x2A19 through CoreBluetooth, peripheral matched to the gamepad by name = `vendorName`, created 3 s after a connect only when needed, so Joy-Con-only setups never see the Bluetooth prompt). The Elite 2's paddles are not offered. Chips show only the input's SF Symbol (Joy-Con: fixed table in `Gamepad.swift`, `l.*`/`r.*` by side; gamepad: from the device), the name as tooltip and accessibility label; an input without a symbol shows its name; menus show symbol and name. **Untested on a device:** GameController events in the background, whether Input Monitoring is needed, the Bluetooth prompt and read, label and symbol names.

## Sources

The Joy-Con protocol facts (report formats, subcommands, button bits, calibration) come from dekuNukem's notes: dekuNukem/Nintendo_Switch_Reverse_Engineering, cross-checked with the Linux hid-nintendo driver and SDL. No third-party code is included.

## License

ISC, Copyright (c) 2026 bo@kbct.de. See `LICENSE`.
