# Implementation Plan: Telekin, spec update

Built from spec snapshot `apps/telekin/spec/` (round 3: vault commit `5dbf3dd`, Autoforge `3ab3b58`; earlier rounds `1b6857c`/`4aa4cef`, first planned against `048aec2`, the later snapshot adds the key menu, previews and the mockup).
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
- [x] Task 12: README, result to the vault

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


---

# Round 3: spec snapshot 5dbf3dd (Autoforge 3ab3b58)

The earlier rounds are finished and installed. This round adds the stick mode, the idle rule that keeps wake-up presses, KeyCombo by character, the keycap menus and window chrome (P7).

## What changes

| Spec change | Code |
|---|---|
| `StickMode precise \| simple`, `SetStickMode`, stored per device type | New enum and event in the core; settings.json gets `stickMode` (missing = precise) |
| `config.full_mode_linger` 2 min; precise holds full mode only while used | IdlePolicy takes the linger from `Config`; the HID shell runs it |
| Wake-up: first press must not be lost, stick ignored until full mode is confirmed | Simple-mode report decoder (buttons + hat); events flow at once; stick events dropped until a 0x30 report arrives |
| simple stick mode: never full mode, 8 directions, fixed mouse/scroll speed, no dead zone | Hat → directions / free stick; fixed deflection; segmented control in the UI |
| Home LED off with every report mode switch Telekin triggers | One more `0x38` send after each switch |
| `KeyCombo.key`: a character is its character, sent as the key that types it in the current layout | `KeyCombo` = modifiers + key name; v1 → v2 settings migration with backup; resolver per layout |
| Telekin's own output never ends up in a key recording | Output events carry a marker the recording tap ignores |
| Keycaps are their own menus (modifier_menu, key_menu), dashed keycap adds a modifier, `key_draft` | Row UI rebuilt; draft kept in the device page state, never stored |
| P7 same window chrome, preview `page_switch`; green dot in the subtitle; "Stick Press" | Chrome check + previews; label rename |

## Decisions (open points, go into the README under *Entscheidungen*)

- **Simple mode, diagonals:** a diagonal keeps the cardinal direction that is already pressed if it belongs to the diagonal, otherwise the vertical one (mirrors the hysteresis of precise mode, at most one direction). The free stick counts as pressed in all 8 values.
- **Simple mode speeds:** fixed deflection 0.5, i.e. half of the precise maximum (mouse 800 pt/s, scroll 1200 px/s). Diagonal vectors are normalised.
- **Left Joy-Con in simple mode:** only the right Joy-Con's bit table was measured (2026-10-14, each button three times). The left table is taken from the reverse-engineering notes and marked unverified until Bo runs the probe with the left Joy-Con.
- **KeyCombo migration:** v1 files are read, converted (named keys by key code, character keys by their label's character) and written as v2 on the next save; the v1 file is copied to `settings.v1.json` first (reversible over irreversible).
- **Characters without a base-layer key** (German `[`, `]`, `/`, `;` need Shift or Option): the resolver tries the base layer, then Shift, then Option and adds that modifier. A character that no layer types is not sent and logged; asked back to the vault (see layouts below).

## Layout check (spec: "verify with two keyboard layouts", done before building)

Read through UCKeyTranslate for each installed (not selected) layout, 2026-10-14:

| Character | US | German | French | Dvorak |
|---|---|---|---|---|
| Z | key 6 | key 16 | key 13 | key 44 |
| Y | 16 | 6 | 16 | 17 |
| A | 0 | 0 | 12 | 0 |
| `[` `]` | 33, 30 | none on the base layer (Option+5/6) | none | 27, 24 |
| `/` | 44 | none (Shift+7) | none | 33 |
| `;` | 41 | none (Shift+comma) | 43 | 6 |

So stored key codes break across layouts (the reason for the spec change), and "the key that types this character" is not always a single plain key.

## Task list (round 3)

- [x] Task 13: Stick mode in the core and storage (`StickMode`, `SetStickMode`, `full_mode_linger`)
- [x] Task 14: Simple-mode report decoder (buttons and hat, right measured, left unverified)
- [x] Task 15: Simple stick in the reducer and output (8 directions, fixed speed)
- [x] Task 16 (needs Bo: wake test and stick mode switch): Mode manager in the HID shell (linger, wake-up presses, stick ignored until full mode, Home LED, stick mode simple)
- [x] Task 17: KeyCombo by character in the core (type, v1 → v2 migration, layout resolver)
- [x] Task 18 (needs Bo: record and send keys on another layout): KeyCombo in the shell (sending, recording, key menu, own output ignored)
- [x] Task 19 (needs Bo: look at it, switch Stick Mode): Window and row UI (stick mode control, Stick Press, subtitle dot, keycap menus, add modifier, key_draft, P7)
- [x] Task 20: Previews key_draft and page_switch; README; lessons and result to the vault

### Checkpoint R3
- `make test` green, `make install`
- 👉 Bo: wake a sleeping Joy-Con (first press works, stick settles), switch Stick Mode, record ⌘[ under US and another layout, check General vs a device page chrome

## Round 4: modifier key events (vault commit `2a4b873`)

Rounds 1–3 above are finished (every task checked); this round extends the plan in place. The snapshot adds one decided rule to `InputPressedAsTrigger`: a key combo's modifiers go out as their own modifier key events (press fn, control, option, shift, command in that order, then the key; release the key, then the modifiers in reverse), so release-driven switchers (Claude Desktop session overlay, ⌃⇥, ⌘⇥) stay open while the input is held and act on release. Telekin's modifier events carry the same marker as its key events. Not decided by the spec: a modifier the user holds on a real keyboard at the same time.

### Decisions (open points, go into the README under *Entscheidungen*)

- **Pure sequence in the core.** `modifierEvents`-style function in `TelekinCore` (next to `keyStroke(for:character:)`): from a `KeyStroke` it returns the ordered press and release events (key code, modifier or not, down/up, flags in effect after the event). Tested; the shell only posts them. Modifier key codes: fn 63, control 59, option 58, shift 56, command 55 (left-hand codes).
- **Flags stay on every event.** Modifier events carry the flags accumulated so far, the key event carries all of them, release events carry the remaining ones, like a real keyboard. Modifier events are posted as `flagsChanged`.
- **Modifiers added by layout** (`keyStroke` adds shift or option when the character needs it) are sent the same way as the combo's own modifiers: they are part of `KeyStroke.modifiers`.
- **Concurrent real-keyboard modifier:** not decided by the spec; no special handling (the flags are explicit per event, so a held real modifier is neither added to nor cleared). Goes under Questions.
- **Held-modifier overlap between mappings** (two held inputs both sending ⌘): second release would send ⌘ up while the first still holds it. Spec silent; no reference counting in this run unless a test shows it matters (Questions).

### Task list (round 4)

- [x] Task 21: Modifier key events in the core (sequence function, tests)
- [x] Task 22: Post the sequence in ActionOutput (marked, flagsChanged), README, Checkpoint R4

Dependency: 21 → 22. Hardware verification (Claude Desktop overlay stays open while held) is Bo's.

### Risks

| Risk | Impact | Mitigation |
|---|---|---|
| `flagsChanged` posted via CGEvent with a keyboard event may be ignored by some apps | Med | Build the event with `CGEvent(keyboardEventSource:virtualKey:keyDown:)`, set `type = .flagsChanged` and flags; Bo tests ⌃⇥ in Claude Desktop |
| Key recording (event tap) sees Telekin's modifier events as user typing | Med | Same `eventMarker` on modifier events; check the recorder's filter covers flagsChanged |
| Tap on a mapping: modifiers down/up in the same instant | Low | Same code path as `actionTapped` (start, end); order fixed by the sequence function |

### Simplifications from planning

None: the rule is a small, contained change.

## Round 5: one source of truth for the selection (vault commit `d5d9cb0`)

Rounds 1–4 above are finished; this round extends the plan in place. The snapshot changes only `Telekin - UI.yaml`: `initial_selection` is now [first connected configured, first configured, first detected, general], and a new `selection_rule` says the sidebar highlight, the window title and the page always name the same item, from the first opening on, also when the selection comes from `initial_selection` rather than a click, with one source of truth.

### Cause (read in `SettingsView.swift`)

`selection` (`@State`, starts `nil`, bound to the sidebar `List`) and `current` (derived: falls back to first configured / first detected / General) are two sources. With `selection == nil` the page and the title (set by the page via `navigationTitle`) show the fallback, but the sidebar `List` highlights nothing. The General button already highlights from `current`, the device rows only from `selection`. Also the fallback ignores `connected`, so the new first rule is missing.

### Decisions (open points, go into the README under *Entscheidungen*)

- **Pure rule in the core.** `initialSelection(of devices: [KnownDeviceType]) -> DeviceType?` in `TelekinCore` (nil = General): first connected and configured, else first configured, else first detected. Tested; the shell maps nil to `.general`. Keeps "first" as the order of `state.devices` (the sidebar's order).
- **One state, always a value.** `selection` becomes `SidebarItem` (non-optional), initialised from the rule in `init` (an explicit `initialSelection` still wins, for previews). `current` is deleted; sidebar, toolbar, title and page read `selection` only. The sidebar `List` binds to it (via an optional adapter binding that ignores `nil`, since `List(selection:)` can emit nil on empty-space clicks), and the General button highlights from it too.
- **Selected type disappears** (detected and unplugged, device removed): the selection is reset with the same rule in one place (`onChange` of the device list), never derived separately in the body. Reset happens in the same update, so the three never disagree for a frame beyond that update.
- **Fresh rule on each opening.** The window object lives on (`isReleasedWhenClosed = false`), so the rule would run once per launch and a Joy-Con connected later would never be preferred. Decision: `showSettings` builds a new `SettingsView` when the window was closed (not when it is merely re-fronted), so every opening applies the rule to the current devices. Window state (size) is unaffected. Spec silent on reopening; goes under *Worth checking*.
- **Devices connecting while the window is open** do not move the selection (the rule is for the initial selection only).

### Task list (round 5)

- [x] Task 23: Initial selection rule in the core (tests first)
- [x] Task 24: One selection state in the window (sidebar, title, page agree), fresh rule per opening, README, Checkpoint R5

Dependency: 23 → 24. Verification of the visual agreement is a snapshot per start case (first connected, first configured only, first detected, General); Bo confirms on the real window after a restart.

### Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Non-optional selection and `List(selection:)` clash (nil on deselect) | Med | Adapter binding ignores nil; snapshot test of the four start cases |
| Previews (`initialSelection:` parameter) change meaning | Low | Keep the parameter, nil means "apply the rule" |
| Devices not yet populated when the view is built (HID connects after launch) | Low | Window is opened by the user after launch; rule re-runs per opening; if the list is empty at build time the result is General (acceptable, noted) |

### Simplifications from planning

None: two small tasks, nothing in the spec costs more than it gives.

## Follow-up run: Settings opens slowly (no new snapshot, spec `d5d9cb0`)

Bo found the window slower since round 5. Measured first (`probe/settings-open-timing.py`), then one fix; no new tasks beyond this.

- [x] Task 25: Reopening does not rebuild the view (cause: round 5's fresh `SettingsView` per reopening, ~430 ms)

## Follow-up run: Settings title stays "Untitled" (no new snapshot, spec `d5d9cb0`)

- [x] Task 26: The window title is the page's `navigationTitle` from the first opening on (cause: window built with `NSWindow(contentViewController:)` and its style changed afterwards)

## Follow-up run: experiments on Settings speed (no new snapshot, spec `d5d9cb0`)

Experiments only (patches in `probe/`); the lazy-rows change of the previous round was reverted by 9d41d2a and restored afterwards.

- [x] Task 28: Experiments (strip probes, flat lazy list, stick footer deferral)
- [x] Task 29: Page state resets when the controller changes (`DevicePage.swift`)
## Follow-up run: lazy rows and faster page switching (no new snapshot, spec `d5d9cb0`)

Bo found switching controllers in the sidebar slow (the detail page is rebuilt). Measured first (`probe/settings-first-open.py`, mode `switch`), then built what the measurements showed.

- Measured: switch 110–140 ms at 12 rows, ~445 ms at 50, ~960 ms at 100, all of it SwiftUI building every row. The per-row `Menu` contents are only ~15 % of that (menus replaced by their labels: 110 → 92 ms), and nothing on top of lazy rows, so the menus stay as they are.
- Decision: `LazyVStack` for the layers and for the rows of a card (`LayerList`). Keeping both pages alive (ZStack) was not tried: lazy rows already bring the switch to ~40–50 ms for any row count.
- `follow_row` needed a change: `scrollTo(rowID)` cannot find a row inside an unbuilt lazy card, so `LayerList` first scrolls to the row's layer (a direct child of the outer lazy stack), then centres the row.

- [x] Task 27: Lazy rows in `LayerList`, `follow_row` scrolling through the layer, measured before/after

## Follow-up run: sidebar always visible (spec `eb56171`, vault `a72cb6b`)

- [x] Task 30: `collapsible: false` (`SettingsView.swift`: fixed `columnVisibility`, toggle removed, `SidebarLock`)

## Follow-up run: 1.0 cut and pre-publish preparation

- Task 31: version 1.0 with the commit count as build number (Makefile, `plutil`), copyright, ISC license, README status/sources/license, comments name dekuNukem's notes, migrated settings written at once. ⌥⇥ recording not verifiable by a builder (needs real keystrokes); the fallback is `probe/key-recording-hid-tap.patch`.

---

# Follow-up plan: dead zone capped at 90 %, 5 % steps (snapshot `a446b16`)

The earlier plan above is built and shipped (1.0); tasks 6–20 there lack a ✅ mark only because their headings were never updated. This section is appended, nothing above was changed.

## Overview

`config.max_dead_zone_percent = 90`, `config.dead_zone_step_percent = 5`. `SetDeadZone` requires `0…90`; a stored value above 90 reads as 90; a stored value between two steps stays until the user changes it. UI.yaml DD-18: slider `0…90`, step 5, also for VoiceOver.

## Dependency graph

Config constants → reducer guard + loader clamp (core) → slider range/step/VoiceOver (view) → README + report. The core part is independent of the view part except for using the same constants.

## Decisions (open points, go into README *Entscheidungen*)

- **Clamp at load, in `SettingsFile`.** One place covers HID reader, UI and previews; the file is rewritten with 90 on the next save. Not clamped in `KnownDeviceType.init`, so tests and previews can still build any value.
- **Slider without `step`, setter snaps to the nearest 5.** Earlier finding (report "dead zone slider without tick marks"): a `step` on macOS 26 draws a tick per step; with 5 it would be 19 ticks. Snapping in the setter gives the spec's behaviour (5 % steps) and keeps the tick-free look. VoiceOver adjusts by 5, clamped to `0…90`. The getter shows the stored value, so a between-step value stays until touched.
- **Dead zone preview circle** keeps `percent / 100` scaling; at 90 % it stays inside the ring.

## Tasks

- Task 32: core, cap and clamp (Config, Reducer, SettingsFile, tests first).
- Task 33: slider range, step and VoiceOver (ControllerSettings).
- Checkpoint: `make test`, `make app`, render check of the Stick block.
- Task 34: README and report.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| `Slider` range change not visually checked | Low | Render the Stick block with the existing snapshot/probe tooling |
| VoiceOver not testable here | Low | Listed in *Worth checking* |

## Open Questions

None.

## Simplifications from planning

None.

---

# Follow-up plan: battery log for diagnostics (snapshot `087a1ed`)

The earlier plans above are finished (their open boxes are Bo's manual checks). This one only adds the battery log from `Telekin - Spec.allium`, in the device-connect rule after the Home LED comment. Spec change: Telekin appends one line to `~/Library/Logs/Telekin/battery.log` for the first full report after each connect, for every full report whose battery level or charging flag differs from the last line of that device type, and for each disconnect. Simple reports add nothing. The file is only appended to, never rotated or read.

## Dependency graph

```
JoyConDecoder: battery byte of full report 0x30  (pure, core)
        │
BatteryLog: last line per type + event -> line to write or nil  (pure, core)
        │
Shell: JoyConHID emits battery readings; a small appender writes the file
        │
README
```

## Architecture decisions (open points, decided here)

- **Decode in the core.** `JoyConLayout.decodeBattery(_ report:) -> BatteryReading?` (level 0/2/4/6/8, charging). Same byte as `tools/batteryprobe.swift` (byte 2 of the report with the ID counted as byte 0: `level = (b >> 5) * 2`, charging = `b & 0x10`). Returns nil for any report that is not 0x30, so simple reports (0x3F) add nothing without a special case.
- **One pure rule for "when to log".** `BatteryLog` holds the last logged entry per `DeviceType` (`reading`, `disconnected`, or none) and returns the line to write. Because a disconnect line is always the last entry before a reconnect, "first full report after each connect" and "differs from the last line" are one comparison; no connect flag. It lives in the core so it is tested without hardware.
- **State sits in the shell, not in `AppState`.** The log is diagnostics only: it is not part of the settings model and must not touch the reducer or the settings file. `JoyConHID` (or a thin owner in `AppDelegate`) keeps one `BatteryLog` value and passes each full report and each disconnect through it.
- **Line format** (the spec fixes the contents, not the layout): `2026-11-04 12:00:00  Joy-Con (R)  level 6, charging no` and `2026-11-04 12:00:05  Joy-Con (R)  disconnected`. Local time with seconds, via `DateFormatter` in the shell; the core takes the already formatted line parts only through a pure `format(date: String, …)`, so tests need no time zone.
- **Appending.** Create `~/Library/Logs/Telekin/` if missing, then append with `FileHandle` (create the file if missing). Failure goes to the existing `log()` and does not stop the app (diagnostics must never block input). The file is never read; the "last line" is in memory only, so after an app restart the first report is logged once.
- **Probes and tests never write the real log.** The appender takes the file URL as a parameter; tests use a temp directory. (The project rule on the real settings file is about settings, but the same care costs nothing.)
- **No UI, no setting, no rotation**: spec excludes them.

## Task list

See `tasks/todo.md`, section "Follow-up: battery log (snapshot 087a1ed)": Tasks 35–37 and one checkpoint.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Battery byte offset wrong when IOKit includes/omits the report ID | Wrong levels logged | Decoder offset follows `decode`, which already counts the ID as byte 0 (`report[0] == 0x30`); test with the measured byte `0x6e` = level 6, not charging (README) |
| Left Joy-Con layout unverified | Left reports might differ | Battery byte position is the same for both sides in the protocol notes; checked only by Bo with a left Joy-Con |
| Two physical Joy-Cons of the same type (`connected_count > 1`) | One disconnect line per device though the type stays connected; levels of two devices interleave in one comparison | Spec keys the log by type; implement as written and list it under *Worth checking* |
| Charging flag flickers | Many log lines | Spec says log every change; no debounce. Log is append-only; note in report if it grows |
| Disk write failure | No log | Report via `log()`; input handling unaffected |

## Open questions

None that block the build. Spec does not say how the line is laid out (decided above, open) or what happens with two Joy-Cons of one type (decided above, open).

## Simplifications from planning

None: the feature is as small as it can be (one decoder function, one pure rule, one appender).

---

# Follow-up: connection overlay with battery (snapshot 1.1.0, source `c61378d`)

Previous snapshot 1.0.1 (battery log, vault `087a1ed`) is built. The earlier plans above are finished; this section covers only the 1.1.0 diff.

## Overview

Spec 1.1.0 adds `battery_level` to `KnownDeviceType`, the rule `BatteryReads` (event `BatteryRead(device_type, level)`), `battery_low`, the config values `battery_low_level = 2` and `overlay_duration = 4 s`, the surface `ConnectionOverlay` and `connection_overlay` in `UI.yaml` (DD-19). The overlay appears on every connect once the level is known, and while connected each time the level drops to 2 or 0.

## Dependency graph

```
Config + KnownDeviceType.battery_level + reducer BatteryRead -> Output.showConnectionOverlay   (core)
ModeMachine: skip the first full report, simple mode reads once   (core)
        │
JoyConHID: emits .batteryRead, requests full mode on connect in simple mode, back to simple   (shell)
        │
AppDelegate wiring + ConnectionOverlay panel and view + previews   (shell)
```

## Architecture decisions (open points, decided here)

- The rules live in the pure core (reducer, `ModeMachine`); the shell only measures (HID) and draws (panel). Matches the existing split.
- `battery_level` is live state, never persisted (`persistentDevices` builds fresh values already).
- "Not the first full report after a connect" is state of the per-device `ModeMachine` (it already knows connect-time mode state), so it is testable without HID.
- Simple stick mode: the machine stays in full mode after connect until one `BatteryRead` was delivered, then requests simple. The existing rule "full report in simple mode → request simple" is suspended only while that read is pending. The pending request is retried like other mode requests (at most once per second).
- Overlay: borderless non-activating `NSPanel` at status-bar level, ignores mouse events, SwiftUI `Capsule` with `.regularMaterial`, ring as trimmed `Circle`; placed below the menu bar, right-aligned under the status items (right edge of the screen with the menu bar minus a margin). A new output while showing replaces the content and restarts the 4 s timer.
- The optional `menu_bar_icon` swap is not built (spec: optional; smallest scope).
- SF Symbol for the controller: `gamecontroller.fill`, checked by rendering in the snapshot.
- Log line text and `BatteryLog` stay as they are (the 1.1.0 text only adds an example line and the per-type remark, both already true).

## Task list

See `tasks/todo.md`, Tasks 39-43.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Whether the first full report after a connect really carries a stale level and the second is correct on the device | Med | Spec measured it (2026-11-04); the skip is one tested rule in the core; Bo checks on the device |
| Simple-mode connect: full mode request lost, machine stuck waiting | Med | Retry in `tick`; the wait never blocks input (simple reports still handled) |
| Overlay position and look cannot be compared with the macOS AirPods pill here | Low | Snapshots (light and dark) in the debug build; position on the device is listed under "Never tested on the real device" |
| Panel at status-bar level stealing focus or clicks | Med | `.nonactivatingPanel`, `ignoresMouseEvents = true`, `canBecomeKey = false` |

## Open questions

None so far. (The `menu_bar_icon` is optional in the spec, so not an open point.)

## Simplifications from planning

None: the spec's parts are cheap relative to what they give. The simple-mode battery read is the only piece that touches the mode machine; it is the smallest way to keep the rule "every connect shows the level".

---

# Follow-up: hold full mode while a game runs (snapshot 1.1.2, source `9dea672`)

Earlier plans above are finished. This covers only the 1.1.2 diff: while any running app declares a games category, every connected Joy-Con is held in full report mode in both stick modes (WoW/SDL re-adds a Joy-Con every few seconds in simple mode).

## Dependency graph

```
isGameCategory(String?) -> Bool, hat(fromStick:deadZone:)   (core, pure)
        │
ModeMachine.gameChanged(_:now:) + game flag in tick/receivedFull/batteryRead   (core)
        │
GameWatcher (NSWorkspace launch/terminate + initial scan, Info.plist category)   (shell)
        │
JoyConHID.gameChanged(_:), full report in simple stick mode with game → 8-way stick   (shell) → AppDelegate wiring
```

## Architecture decisions (open points, decided here)

- Core stays pure: `ModeMachine` gets one input, `gameChanged(_ running: Bool, now:) -> [ModeCommand]`, and keeps the flag. Game running means: precise never sleeps (tick suppressed), simple never requests simple on a full report and after the battery read; a game start requests full at once; a game end in precise restarts the linger from that moment (`lastActivity = now`), in simple requests simple.
- New `StickSource.analogAsHat`: in simple stick mode held in full, the analog stick is mapped to the 8 hat sectors (outside the dead zone, 45° sectors, `up` = away from hand like the existing stick vector) and fed through the existing `simpleStick`, so mappings and fixed speed are identical to real simple mode.
- Game detection in the shell, `GameWatcher`: `NSWorkspace.shared.runningApplications`, each app's `bundleURL` Info.plist `LSApplicationCategoryType`; match `public.app-category.games` or prefix `public.app-category.` + suffix `-games` (pure function in core, tested). Updated by `didLaunchApplication`/`didTerminateApplication` notifications; the set of running games is recomputed from the list (no counter drift). No private API, no new permission.
- Telekin itself is not a game (its category is a utility); nothing special needed.
- Verified inside the real app, not only in a probe: the spec asks to check that reading Info.plists works with Telekin's rights. `probe/` script runs the same code path against running apps (e.g. a stub bundle with `LSApplicationCategoryType`), see Task 3. Real WoW/Joy-Con not available here: reported as untested.

## Task list

See `tasks/todo.md`, Tasks 44-47.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Info.plist of a running app unreadable under Telekin's rights (sandbox none, but protected bundles) | Med | Unreadable counts as no game; probe with a stub game app launched as another process |
| Analog→8-way differs from the real hat feel | Low | Same `simpleStick` downstream; sector boundaries decided, tested |
| Full-mode hold interacts with the battery-pending state in simple mode | Med | Tests for each order of connect, game start, battery read, game end |
| Device untested (no Joy-Con/WoW) | Med | State in report; logic in pure core with tests |

## Open questions

None blocking. The analog sector boundaries are open in the spec ("8 directions") and decided here.

## Simplifications from planning

None: the feature is small. The only cost driver is the analog→hat mapping; the spec's own guidance already keeps it minimal.

---

# Round: gamepads through GameController (snapshot 1.2.0, source `dbe3c3a`)

Earlier plans above are finished. This covers the 1.2.0 diff: extended gamepads (Xbox Elite 2 first) as a second device family next to the Joy-Cons; battery in percent; Bluetooth battery fallback.

## Dependency graph

```
DeviceType.family, Input.stickID, labels registry, gamepad input list, inputs(of:)   (core)
Battery in percent (Config.batteryLowPercent 25, reducer rule, ring fill /100)   (core + overlay)
SetStickMode only for joy_con; duplicates per stick   (core)
GamepadStick (dead zone + direction with hysteresis, per stick)   (core, pure)
        │
GamepadInput (GameController: connect, buttons, sticks, battery poll)   (shell)
BluetoothBattery (CoreBluetooth 0x180F/0x2A19 fallback, lazy permission)   (shell)
        │
AppDelegate wiring, per-stick vectors for continuous actions, UI (no stick mode for gamepads, labels/symbols)
```

## Architecture decisions (open points, decided here)

- `DeviceType` gets `family` (default `.joyCon`; stored only when `gamepad`, so existing files and all Joy-Con call sites stay unchanged). `Input` gets `stickID: String?` (nil for Joy-Cons, stored only when set).
- Gamepad input names are GameController's element keys ("Button A", "Left Thumbstick Up", "Left Thumbstick"); the free stick uses the stick's own key. The fixed extended-profile list lives in core in display order (bumpers, triggers, face buttons, D-pad, Menu/View/Home, left stick, right stick), one function `inputs(of:)` replaces the three `JoyConLayout.forDeviceType` uses.
- Labels from the device: a small registry in core (`InputLabels`) filled by the shell at connect from `sfSymbolsName`/`localizedName`; `Input.displayName` and `Chip` consult it; unknown keys fall back to the key. Not shown until the device was connected once in this run (fallback = key).
- Battery is a percentage everywhere; the Joy-Con's levels 8/6/4/2/0 are converted at the HID edge (×12.5), `BatteryLog` keeps raw levels. Overlay rule: at or below 25 once on crossing, once at 0.
- GameController battery read by polling on Telekin's 10 s tick plus shortly after connect (open in the spec); a gamepad with unknown battery state falls back to CoreBluetooth, matched to the peripheral by name = `vendorName` (as probed), created lazily so no prompt for Joy-Con-only setups.
- Per-stick vectors: continuous actions look the stick up by the mapping's input `stickID`.

## Task list

See `tasks/todo.md`, Tasks 48-55.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| No gamepad here: GameController, background events and Bluetooth permission untested | High | Logic in pure core with tests; shell kept thin; reported as untested; Input Monitoring question into the report |
| Name matching peripheral to controller | Med | Name = vendorName as probed; no match → no battery, no overlay |
| Settings-file compatibility | Med | New fields optional and written only when used; test old file loads |

## Open questions

None blocking.

## Simplifications from planning

CoreBluetooth battery needs a delegate state machine and a permission flow for one device; it gives the only battery on the Elite 2, so it stays, but it is the largest untestable part.

---

# Round: mappings per app (snapshot 1.3.0, source `32bc95c`)

Earlier plans above are finished. This covers the 1.3.0 diff: known apps, mappings for one app that lie over the general ones, moving and copying mappings, the scope bar on the device page, settings file version 3.

## Dependency graph

```
KnownApp, Mapping.forApp, AppState.apps/frontAppID   (core)
  ├─ applies / replaced / samePlace / duplicates per app / tap_only per row   (core, pure)
  ├─ events: frontAppChanged, addKnownApp, removeKnownApp, moveMapping, copyMapping, addMapping/plusPressed forApp   (core)
  └─ settings file version 3 (apps, forApp), v2 read as general, settings.v2.json kept   (core)
        │
FrontApp watcher, RunningApps + icons   (edge)  ── AppDelegate wiring
        │
Scope bar, app view (own rows, dimmed general rows, Override, Replaced, hint), context menu Move/Copy,
drag onto the scope bar (⌥/⌘), conflict alert, Remove app, previews   (UI)
```

## Architecture decisions (open points, decided here)

- `Mapping.forApp` is the app's bundle identifier (nil = general); `KnownApp` holds `bundleID` and `name`. A file whose mapping names an app that isn't in its list, or that lists an app twice, is unreadable (moved aside), never repaired.
- Which mappings apply is one Core function (`AppState.applyingMappings(of:)`), used by pressing, tapping, the modifiers and ending running actions; it replaces `activeMappings(of:)`.
- The running apps to offer are chosen in the Core (`addableApps`): sorted by name, without Telekin and the known apps; the Edge lists apps with a Dock icon (`activationPolicy == .regular`). Icons come from the Edge through closures the composition root hands to the views (R5).
- `copyMapping` carries the new row's id, like `addMapping`; the Core emits `followRow` for the copy, and the list follows only a row it shows (so a copy into another scope never becomes a hidden selection that Delete would remove).
- The scope bar is a top safe-area inset of the device page with the bar material and custom flat buttons (not the accessory-bar style, which is unverified); overflow measured with the system font.
- Drag: rows are dragged as their id (plain text); the drop delegate reads ⌥/⌘ from `NSEvent.modifierFlags` and proposes copy or move, so the system pointer shows the green plus.

## Task list

See `tasks/todo.md`, Tasks 56-60.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Full-screen games reported differently as front app | Med | Probe the notification with ordinary apps; game untested, in the report |
| Drag modifiers in SwiftUI | Med | Read modifier flags in the drop delegate; context menu does the same without dragging |
| Older Telekin reads a v3 file | Low | It moves an unknown version aside; settings.v2.json stays |

## Open questions

None blocking.

---

# Plan: review findings of 1.3.0 (source `7dc5f1f`)

Earlier plans above are finished. This covers the review findings folded into the spec after the 1.3.0 build.

- Core: `AppState.ownBundleID` (Telekin's own bundle identifier, set at start); `addKnownApp` refuses it. Tests for FrontAppChanges (a held modifier survives a front change away and back; a general free-stick action ends when an app's stick direction replaces it) and for Keep Both (both rows `.duplicate`).
- UI: the Remove-app button counts singular/plural; a scope change clears recording, key drafts, the pending placement, the drop target and the dragged row; a move or copy clears the selection before it is sent; the drag uses an exported custom type visible only to Telekin's process, and a drop acts only when its payload is the dragged row; Move to / Copy to items are identified by bundle identifier.
- Edge: `FrontApp.refresh()` reports the front app again when Settings closes (Telekin is an accessory app, so closing its window may hand focus back without an activation notification).

---

# Plan: extra modifiers (snapshot 1.4.0, source `6cf1226`)

Earlier plans above are finished. A list per device type and scope of buttons that count as modifiers without a mapping (DD-29).

## Architecture decisions (open points, decided here)

- `ExtraModifier { forApp, modifier }` lives in `DeviceSettings.extraModifiers`; it holds a `Modifier`, which can't be the free stick, so `FreeStickNeverExtraModifier` is a type, not a check. Events name it by device type, app and modifier (no id: that pair is unique per type).
- `AppState.modifierInputs(of:)` adds the extra modifiers that apply (general, or the front app's); tap_only counts those the row sees (its app, or the app whose view shows it, and the general ones).
- Held modifiers stay as the spec's rules write them (`held_modifiers` is computed from what is held now); see the report's question on "keeps the role it was pressed with".
- Settings file version 4: each device type writes `extraModifiers` only when it has some (as `forApp`); a version 3 file is kept as `settings.v3.json`; an extra modifier for an unknown app, twice, or in a version 3 file makes the file unreadable.
- Layers: `layers(forApp:)` adds an empty layer for an extra modifier of that scope without a mapping whose modifier set is exactly that one button; the UI draws it as one muted line.

## Task list

See `tasks/todo.md`, Tasks 64-67.

---

# Plan: Compatibility block and the All Apps layer defect (snapshot 1.4.1, source `4af3c5c`)

Earlier plans above are finished.

- Defect `layers.extra_modifier_layer.only_its_own_scope`: reproduced first with a snapshot that opens an app's view and switches to All Apps (`device-scope-back`): All Apps showed the app's rows and its empty "ZR held" layer. Cause: both scopes' layers have the same ids in one lazy stack; fix: one identity per scope for the stack.
- The extra modifiers block becomes "Compatibility" with the row "Additional Modifiers" and no help line; in an app's view right below its own layers, above "All Apps"; under All Apps also below the empty state.
- The tap badge's tooltip says "<input> is an additional modifier." when no mapping holds the input.
- No Core change: the AddExtraModifier prose now says what was built in 1.4.0.
