# Implementation Plan: Telekin, spec update

Built from spec snapshot `apps/telekin/spec/` (vault commit `1b6857c`, Autoforge `4aa4cef`; first planned against `048aec2`, the later snapshot adds the key menu, previews and the mockup).
The previous plan (snapshot `58e89fb`) is finished and lives in git history; this one covers only what the new snapshot changes on top of the working app.

## Overview

The core app (Joy-Con reading, triggering, output, storage, permission) stays. What changes:

| Change in the spec | Effect on the code |
|---|---|
| Detection → InputRecording, `has_twin` → `has_duplicate`, `recording_timeout` | Rename through core, shell, tests, UI texts |
| `Mapping.tap_only` (derived) | New computed property in the core, shown as a "tap" badge |
| `KeyModifier` gains `fn`; KeyCombo = modifier set + one key | Add `fn`; keep `keyCode` + `label` as the representation (see decisions) |
| `ActionKeyRecordingTakesAnyCombination` (⌘⇥, ⌥⇥, Esc cancels) | Recorder uses an active event tap instead of local key events |
| Key menu (DD-15): keycaps open a menu with modifiers and key groups; Esc, F13–F20 and intercepted combinations are chosen there; recording moves to a hover button | `KeyRecorder` becomes an accent field shown only while recording; new key catalogue and menu |
| `previews` in UI.yaml | One `#Preview` per listed state, light and dark, as acceptance checklist |
| Idle Joy-Con must sleep like without Telekin | Fall back from full mode to simple mode after idle |
| `UI.yaml` replaces the DeviceSettings guidance; new GeneralSettings surface | Rebuild of `SettingsView.swift`: layers, chips, overlay sheet, follow_row, keyboard, General page |
| Decided content moved from @guidance into comments | Re-checked against the code: Home LED off, permission prompt, stick directions, Mission Control directly are already built; nothing to change |

## Architecture decisions

Open points (decide here, go into the README under *Entscheidungen*):

- **Key recorder = active `CGEventTap` while recording.** The tap swallows the key events it records, so ⌘⇥ and ⌥⇥ never reach the system or the window. It needs the Accessibility grant, which Telekin needs anyway; without it the recorder falls back to local key events (as today) and the field says so. Esc cancels, a click elsewhere cancels.
  Not verifiable without the real app: the scratch tap in this session was denied (no grant for the shell). Task 3 is the first thing Bo tests.
- **`fn` flag.** macOS sets the fn flag on arrow keys, navigation keys and function keys by itself. The recorder drops it for those keys, otherwise ← would record as fn+←; for every other key it is recorded as `fn`.
- **KeyCombo representation.** The spec says `key: String` "as macOS names it". The code keeps the virtual key code (needed to send the event) and the display label. Stored files stay valid, `fn` is an additive enum value, so `settings.json` stays at version 1.
- **Idle sleep.** After a Joy-Con had no input for `idle_to_simple_mode` (2 min, a code constant, not a setting; the spec says the setting comes later), Telekin sends `0x03 0x3F`. In simple mode the Joy-Con reports only on change, so macOS sees it idle and disconnects it after its own ~15 min. The first report in simple mode makes Telekin switch back to full mode (the existing 0x3F handling); that first press itself is lost. Activity = a button press/release or a stick beyond the dead zone.
  `TODO(perf)`-style ceiling: the lost first press is accepted; decoding simple-mode buttons would avoid it.
- **Key menu.** The fixed groups (Function Keys F1–F20, Special Keys incl. Esc, Navigation) are a catalogue in `TelekinCore` (key codes and names). Letters, Digits and Punctuation depend on the keyboard layout: the shell asks `UCKeyTranslate` which character each physical key code types and sorts them into the groups. Choosing a key keeps the modifiers; modifiers toggle and the menu closes. Media keys are out.
- **Recorder as a field.** The keycaps are a menu; while recording, an accent field "Type Shortcut…" replaces them (`KeyRecording` tap, local-event fallback without the grant). State: which row records keys, held by the device page so the context menu and the effect menu can start it too.
- **Layers are pure.** Section grouping and ordering (`modifier count ascending, canonical input order`, rows by canonical input order, rows without input last) is a function in `TelekinCore`, tested; the view only draws it.
- **SwiftUI layout as in `UI.yaml` suggestions:** `NavigationSplitView`, unified toolbar, `List` with selection and one `Section` per layer, `ScrollViewReader` for follow_row, `.sheet` for the recording overlay, `ContentUnavailableView` for the empty state. The file is split into small views (sidebar, general page, device page, row, overlay) instead of one 350-line file.
- **Permission banner replaces the dismissible prompt.** `AppStarts` still opens Settings with the prompt; the yellow banner on the device page (and the Accessibility line on General) is that prompt, shown for as long as the grant is missing. It does not block anything.
- **Cancel reasons.** `timeout` and `device_disconnected` become values of `CancelReason`; the reducer reports how a recording ended, so the UI can run follow_row only for `completed`.

Binding points checked against the code (no deviation planned): all `-- Fixed:` items hold; the decided rule comments (Home LED, stick directions, Mission Control, tap behaviour) match the existing implementation.

## Dependency graph

```
Rename (1) ── Layers/tap_only in core (2) ── Window shell + General (5) ── Layers list + rows (6) ─┬─ Edit chips/effects/keys (7) ─┬─ Recording overlay + add (9) ── follow_row (10) ── Keyboard/menus (11)
                                                                                                    └─ Stick section (8)           │
Key recorder (3) ───────────────────────────────────────────────────────────────────────────────────┘ (7 reuses it)
Idle sleep (4)  (independent)
```

## Task list

Details, acceptance criteria and verification per task in `todo.md`.

### Phase 1: Vocabulary and core
- [x] Task 1: Rename Detection → InputRecording, has_twin → has_duplicate, CancelReason complete
- [x] Task 2: `tap_only` and layer grouping in the core

### Phase 2: Risky foundations (hardware, macOS behaviour)
- [x] Task 3 (needs Bo: record ⌥⇥ and ⌘⇥ in the installed app): Action key recording takes any combination (`fn`, event tap)
- [x] Task 4 (needs Bo: 15 min idle experiment): Idle Joy-Con sleeps (simple mode after idle)

### Checkpoint A
- `make test` green, `make app` builds
- 👉 Bo: record ⌥⇥ and ⌘⇥ as an action key, window must not switch; leave a Joy-Con idle 15+ minutes and see it disconnect

### Phase 3: Settings window per UI.yaml
- [x] Task 5: Window shell: split view, sidebar, General page, permission banner
- [x] Task 6: Device page: layers, rows, status, tap badge, empty state
- [x] Task 7: Edit in the row: chip menus, effect menu, keycaps recorder
- [x] Task 7b: Key menu (DD-15) and recorder field
- [x] Task 8: Stick section with dead zone slider and preview
- [x] Task 9: Add mapping and the input recording sheet
- [x] Task 10: follow_row: select, scroll, highlight, focus
- [x] Task 11: Keyboard shortcuts, context menu, Remove Device
- [x] Task 11b: Previews for the states in UI.yaml

### Checkpoint B
- From the real Joy-Con: build the yardstick layout in the new window (+ records, rows land in their layers, edit chains and keys, dead zone)

### Phase 4: Finish
- [ ] Task 12: README, result to the vault

### Checkpoint: Complete
- All criteria met; `kind: result` file in the vault

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| ⌘⇥ / ⌥⇥ not capturable by a session event tap, or WindowServer handles it before the tap | High | Task 3 first, Bo tests on the real app; fallback: tap at `cghidEventTap`; if still impossible, ask back (spec guarantee says "as far as macOS allows") |
| Simple mode does not make macOS count the Joy-Con as idle, or macOS does not disconnect it | Medium | Task 4 is an experiment first; if it fails, try disconnecting from the HID side or ask back |
| Lost first input after idle wake feels bad | Low | Accepted and documented; upgrade path in the decision above |
| SwiftUI `List` selection, `scrollTo` and animated section moves behave differently from the hints | Medium | Tasks 6 and 10 are separate; fall back to the hints' caveats (no Return-to-open) |
| Sheet and Esc handling in a menu bar (LSUIElement) app | Medium | Task 9 tests Esc, Cancel and timeout explicitly |
| Rewrite of `SettingsView.swift` breaks working editing | Medium | Phase 3 is sliced so the window works after every task; storage and reducer tests stay green |

## Decisions the spec order settles (go into the `kind: result` file)

- `ActionTapped` on continuous actions still does nothing (carried over).

## Open questions

None. The Esc question (inbox file `2026-10-13 1757 Autoforge telekin Esc als Aktion`) is answered by snapshot `1b6857c`: Esc is chosen from the key menu.
