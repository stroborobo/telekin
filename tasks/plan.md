# Implementation Plan: Telekin

Built from spec snapshot `apps/telekin/spec/` (vault commit `58e89fb`, Autoforge `947b35c`).

## Overview

A macOS menu bar app that reads the right and left Joy-Con through raw HID and turns button presses and stick movement into key combinations, left/right/middle clicks, mouse movement, scrolling and Mission Control.
Bo builds the whole layout himself in a Settings window, starting from no mappings.
Yardstick: with buttons only, start/stop dictation, send, scroll, switch sessions and delete dictated text, and change any mapping without code.

## Architecture decisions (frei, go into the README under *Entscheidungen*)

- **Swift package, three targets, plain `make`.** `TelekinCore` (library, pure logic, no AppKit/IOKit), `Telekin` (executable: AppKit, IOKit, SwiftUI views), `TelekinCoreTests` (Swift Testing).
  `swift test` works with the installed toolchain (checked in scratch).
  The Makefile builds with `swift build`, wraps the binary into `build/Telekin.app`, signs it with "Apple Development" like `experiments/joycon-f12`, and `make install` copies it to `/Applications`.
- **Explicit entry point.** `main.swift` builds `NSApplication` by hand and calls `main()` at the end; no `@main`, no SwiftUI `App`.
  SwiftUI only for the Settings window content, hosted in an `NSHostingController`; the menu bar is a plain `NSStatusItem`.
- **The spec as one pure reducer.** `reduce(state, event, now) -> (state, [Output])` in `TelekinCore` implements the rules one to one: device connections, mapping edits, detection, press/release with modifiers and taps, permission, quit.
  Outputs are `actionStarted/Ended/Tapped(mapping)`, `openSettings(prompt:)`, `persist`.
  The app shell only translates: HID → events, outputs → CGEvent / NSWorkspace / disk.
  This is where the tests live; the shell stays thin.
- **Joy-Con decoding is pure too.** `JoyConDecoder` in `TelekinCore`: full report `0x30` bytes + dead zone + previous state → input pressed/released events and the stick vector.
  Button tables per device type (R: product `0x2007`, L: `0x2006`, unverified) and the upright orientation live here.
- **Always full report mode `0x30`.** Step 0 showed the Joy-Con can sit in simple mode `0x3F` (8-way hat, no analog values, no battery).
  The dead zone setting and "faster the further it is pushed" need analog values, so the app sends subcommand `0x03 0x30` on every connect (code from `joycon-f12/hidprobe.swift`).
  Cost: the Joy-Con sends ~86 reports/s instead of only on change, likely more battery drain on the controller (unmeasured).
  `TODO(perf)`: revisit if the battery experiment shows a large difference; then switch to `0x30` only while a stick input is mapped or detection runs.
- **Mission Control** opens `/System/Applications/Mission Control.app` through `NSWorkspace` on `actionStarted`/`actionTapped`; independent of the system shortcut. Cheap, so it stays in this build.
- **Permission probe.** `AXIsProcessTrusted()` can answer stale; the app probes by creating a no-op `CGEventTap` (`.defaultTap`), which only succeeds with the Accessibility grant, every 2 s.
- **Storage.** Configured device types, mappings and dead zones as JSON in `~/Library/Application Support/Telekin/settings.json`, written atomically after every change (no half results). Detected-only types are not stored.
  Reading a broken file: move it aside as `settings.broken-<timestamp>.json`, start empty, show the error and the path in Settings. (Order level 1: nothing gets lost.)
- **Open at login** through `SMAppService.mainApp`.

## Dependency graph

```
JoyConDecoder ─┐
               ├─ HID shell (connect, 0x30, reports) ─┐
Core reducer ──┤                                      ├─ App wiring ─ Settings UI ─ Detection overlay
               └─ Output shell (CGEvent, NSWorkspace)─┘        │
Storage ───────────────────────────────────────────────────────┘
Package + bundle + signing (walking skeleton) under everything
```

## Task list

Details, acceptance criteria and verification per task in `todo.md`.

### Phase 1: Risky foundations
- [x] Task 1: Walking skeleton: signed menu bar app with About and Quit, `make install`
- [x] Task 2: Read the Joy-Con: connect/disconnect, full mode, decoded inputs logged
- [x] Task 3: Core reducer for triggering: press/release, modifiers, taps, twins, status

### Checkpoint A
- Bo presses every button on the right Joy-Con; the app log names each one and every stick direction, the free stick shows analog values.

### Phase 2: First end-to-end path (dictation)
- [x] Task 4: Settings window: device sidebar, mapping rows, storage
- [x] Task 5: Chain by dropdowns, key action by recorder, keys reach macOS
- [x] Task 6: Permission: first start, prompt, deep link, menu warning, live check

### Checkpoint B
- From an empty `settings.json`: Bo adds "A → F12" and "X → Return" in Settings; dictation in Claude Code starts and sends. Change A to B: works right away.

### Phase 3: The rest of the yardstick
- [x] Task 7: Chain detection overlay (Escape, Cancel, timeout, disconnect)
- [x] Task 8: Stick: directions as triggers, dead zone setting
- [x] Task 9: Mouse: left/right/middle click with drag, mouse move from the free stick
- [x] Task 10: Scroll from the free stick, Mission Control

### Checkpoint C
- The whole yardstick with buttons only: dictation start/stop, send, scroll, switch sessions, delete dictated text.

### Phase 4: Finish
- [x] Task 11: Open at login, Quit releases everything, remove device type
- [x] Task 12 (left Joy-Con untested): Left Joy-Con, README, result to the vault

### Checkpoint: Complete
- All tasks' criteria met; `kind: result` file in the vault.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Joy-Con ignores or loses full mode after reconnect/sleep | High | Task 2 sends `0x03 0x30` on every match; test reconnect with the Sync button |
| Home button only reports a 1 ms blip (as in GameController) | Low | Task 2 checks raw HID; if so, Home works only as a tap trigger, noted in README |
| Left Joy-Con PID `0x2006` and bit layout unverified | Medium | Tables from the reverse engineering notes; Task 12 verifies with Bo's left Joy-Con |
| SwiftUI without `App`/`@main`: Settings window focus, Escape handling in a menu bar (LSUIElement) app | Medium | Task 4 activates the app on opening Settings; Task 7 tests Escape explicitly |
| Signing certificate expires or keychain lacks WWDR G3 | Low | Known from `joycon-f12`; Makefile fails loudly, README says how to fix |
| CGEvent key down/up for keys held while macOS changes focus | Low | Quit and disconnect release everything (spec rules); Task 11 verifies |

## Decisions the spec order settles (go into the `kind: result` file)

- `ActionTapped` on a mapping with a continuous action (a free stick as modifier with its own scroll row): does nothing. A tap has no position to stream (level 2).
- A broken `settings.json` is moved aside, never overwritten (level 1).

## Open questions

None blocking. All step-0 questions are answered in snapshot `06369af`; `0a34c58` only adds middle_click.
Battery cost of full mode: separate experiment, offered to Bo, not part of this build.
