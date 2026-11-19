# Telekin: tasks (spec update 048aec2, extended for 1b6857c)

Commands (all inside `apps/telekin/`): `make test`, `make app`, `make install`, `make run` (log in `build/app.log`).
The previous task list (snapshot 58e89fb) is finished; see git history.

## Phase 1: Vocabulary and core

### Task 1: Rename to the new vocabulary ✅
**Description:** Detection → InputRecording everywhere (types, events, reducer cases, config `recordingTimeout`, tests, UI texts, comments); `hasTwin` → `hasDuplicate` and its tooltip text; `CancelReason` gets `timeout` and `deviceDisconnected`, and the reducer sets the reason when a recording ends so the UI can tell how it ended. "detected" stays only for a connected, unconfigured type.
**Acceptance criteria:**
- [ ] No `detection`/`twin` left in `Sources/`, `Tests/`, README (except history); `grep -ri "detect"` only hits `detected`
- [ ] A recording that times out or whose device disconnects ends with the matching reason (tests)
- [ ] All existing tests pass under the new names
**Verification:** `make test`; `make app` builds.
**Dependencies:** None
**Files:** `Model.swift`, `Reducer.swift`, `ChainRecogniser.swift`, `Config.swift`, `Store.swift`, `SettingsView.swift`, `Tests/*`
**Scope:** M

### Task 2: `tap_only` and layers in the core ✅
**Description:** `Mapping.tapOnly(in: KnownDeviceType)` (input is in the owner's modifier inputs, derived, never stored) and a pure `layers(of: KnownDeviceType)` returning sections: grouped by modifier set, ordered by modifier count then canonical input order of the modifiers, rows by canonical input order, rows without input last. Needs the canonical input order per device type (today in `JoyConDecoder`/`Input`).
**Acceptance criteria:**
- [ ] Tests: tap_only true for ZR when "ZR + A" is active and "ZR → F12" exists; false when the modifier mapping is disabled; false for non-modifier inputs
- [ ] Tests: layer order, row order, empty-input rows last, row moves layer after `setChain`
**Verification:** `make test`
**Dependencies:** 1
**Files:** `Model.swift`, `Layers.swift` (new), `Tests/TelekinCoreTests/LayersTests.swift`
**Scope:** S

## Phase 2: Risky foundations

### Task 3: Action key recording takes any combination ✅ (manual check with Bo open)
**Description:** `fn` added to `KeyModifier` (symbol "fn", CGEvent flag `maskSecondaryFn`, dropped for arrows/nav/function keys). The recorder becomes a small controller `KeyRecording` (start, stop, callback) that installs an active `CGEventTap` while recording, swallows key events and flag changes, records the first non-modifier key with its modifiers, cancels on Esc or a click elsewhere. Without the grant it falls back to local events and says so. The existing `RecorderView` hosts it for now; Task 7 reuses the controller for the keycaps.
**Acceptance criteria:**
- [ ] Core: `KeyCombo.make` with `fn`; old `settings.json` (no `fn`) still loads (test with the shape of the real file)
- [ ] 👉 In the running app: recording ⌥⇥, ⌘⇥ and ⌘Space sets the action; the window does not switch, Spotlight does not open
- [ ] Esc ends recording without a change; clicking elsewhere ends it without a change
- [ ] Sent `fn`+key reaches macOS with the fn flag (ActionOutput)
**Verification:** `make test`; `make install`, manual with Bo.
**Dependencies:** None
**Files:** `Model.swift`, `KeyCombo.swift`, `KeyRecorder.swift`, `ActionOutput.swift`, `Tests/TelekinCoreTests/KeyComboTests.swift`, `StorageTests.swift`
**Scope:** M
**Open:** if the session tap cannot see ⌘⇥, try `cghidEventTap`; if that fails too, ask back.

### Task 4: Idle Joy-Con sleeps ✅ (idle experiment with Bo open)
**Description:** Pure `IdlePolicy` in the core (last activity, now, constant `idleToSimpleMode` = 2 min → should go to simple mode). The HID shell tracks activity per device (press/release, stick beyond the dead zone), sends `0x03 0x3F` when the policy says so, and sends `0x03 0x30` again on the first simple-mode report (existing path, without its 1 s throttle swallowing the wake). Running actions end when it goes idle (nothing is held then anyway).
**Acceptance criteria:**
- [ ] Policy tests: activity resets, idle after the limit, stick drift inside the dead zone is not activity
- [ ] Log shows `idle → simple mode` and `wake → full mode`; after waking, buttons work
- [ ] 👉 Joy-Con left idle for 15+ minutes disconnects like without Telekin (log shows disconnect); reconnect works
**Verification:** `make test`; manual experiment with Bo.
**Dependencies:** None
**Files:** `IdlePolicy.swift` (new), `JoyConHID.swift`, `Tests/TelekinCoreTests/IdlePolicyTests.swift`
**Scope:** S
**Open:** if simple mode does not make macOS disconnect it, try closing the device handle from the HID side; if still not, ask back.

### Checkpoint A
- [ ] `make test` green, `make app` builds
- [ ] 👉 Bo: ⌥⇥/⌘⇥ recording works; idle experiment started
- [ ] Review with Bo before Phase 3

## Phase 3: Settings window per UI.yaml

### Task 5: Window shell, sidebar, General, banner ✅ (not yet seen on screen)
**Description:** Split `SettingsView.swift` into views. Unified window (title in the toolbar bar, translucent sidebar), sidebar sections Configured (with connected dot) and Detected (secondary, "Set Up" button), General pinned at the bottom; initial selection first configured → first detected → General. General page: Open at Login switch (`SMAppService`), Accessibility line (Granted / Not Granted + Grant Access…). Permission banner (yellow, full width) on the device page replaces the dismissible prompt. The device page stays the old list for now.
**Acceptance criteria:**
- [ ] Selection rule as in the spec; "Set Up" configures a detected type (AddMapping) and selects it
- [ ] Open at Login toggles the login item; Accessibility line follows the permission live
- [ ] Banner shows without the grant and its button opens the Accessibility pane
**Verification:** `make app`, manual: all three selections, grant/revoke.
**Dependencies:** 1
**Files:** `SettingsView.swift`, `Sidebar.swift`, `GeneralPage.swift`, `PermissionBanner.swift` (new), `StatusMenu.swift` if it opens Settings
**Scope:** M

### Task 6: Device page: layers and rows
**Description:** Header title + subtitle (Connected/Not Connected). Content is the pure `layers(of:)` as a `List` with selection, one inset section per layer ("No Modifier" / "<chips> held"). Row = grid: enabled switch (mini), chain chips (modifiers dimmed), arrow, action (effect symbol + name or keycaps, dashed "Choose Action" placeholder), tap badge with tooltip, trailing status symbol (invalid, duplicate) with tooltip, delete on hover. Empty state view. Editing comes in Task 7.
**Acceptance criteria:**
- [ ] Rows land in the right layer and order; a row without input is last in its layer
- [ ] Tap badge on exactly the rows `tapOnly` says, tooltip names the chains
- [ ] Invalid/duplicate show the symbols and tooltips; no coloured row backgrounds
- [ ] Enabled switch and delete work; empty state shows when there are no mappings
**Verification:** `make app`, manual with a real `settings.json`; `make test`.
**Dependencies:** 2, 5
**Files:** `DevicePage.swift`, `LayerList.swift`, `MappingRowView.swift`, `Chip.swift` (new)
**Scope:** M

### Task 7: Edit in the row
**Description:** Chips are menus: input chip → `input_menu` (Buttons, Stick ▸ Direction/Free/Press, checkmark on current), modifier chip → same minus free stick and chain members, plus Remove; hover "add modifier" dashed chip; effect button → `effect_menu` with symbols and "Free Stick Only" section; keycaps click → `KeyRecording` from Task 3 (accent field "Type Shortcut…"); `Record on Controller…` entry present but wired in Task 9. All edits go through SetChain/AssignAction; incompatible effects stay selectable and show "invalid".
**Acceptance criteria:**
- [ ] Every menu item sends the right event; checkmarks follow the state
- [ ] Row moves into its new layer immediately after a chain change
- [ ] Keycaps recording works as in Task 3, also ⌥⇥
**Verification:** `make app`, manual; `make test` (reducer tests untouched).
**Dependencies:** 3, 6
**Files:** `InputMenu.swift`, `EffectMenu.swift`, `MappingRowView.swift`, `KeyRecorder.swift`
**Scope:** M

### Task 7b: Key menu and recorder field
**Description:** Per DD-15. The keycaps (or the "Choose Keys" dashed placeholder) are a menu: "Record Keys…", Modifiers (⌘ ⌥ ⌃ ⇧ fn as checkmarks, each click toggles and closes; only shown once a key is set), Key groups as submenus (Letters and Digits, Punctuation of the current layout, Function Keys F1–F20, Special Keys incl. Esc, Return, Tab, Space, Delete, Forward Delete, Navigation). Choosing a key keeps the modifiers. Recording moves to a hover button next to the keycaps and the menu item; choosing "Key Combination" in the effect menu with no keys starts it. While recording, an accent field "Type Shortcut…" replaces the keycaps (Task 3's tap, Esc or a click elsewhere cancels). Core: key catalogue and `KeyCombo` helpers (toggle a modifier, set a key). Shell: layout-aware names for letters, digits and punctuation.
**Acceptance criteria:**
- [ ] Core tests: toggling a modifier, choosing a key keeps modifiers, catalogue has F1–F20, Esc, the navigation keys with the right key codes, labels via `KeyCombo.make`
- [ ] Choosing Esc sets the action to ⎋; choosing F13 sets F13; modifiers section hidden without a key
- [ ] Effect menu: Key Combination with no keys starts recording; with keys it keeps them
- [ ] Letter and punctuation keys send the physical key the layout names (checked on Bo's layout)
**Verification:** `make test`; `make app`, manual with Bo.
**Dependencies:** 3, 7
**Files:** `KeyCatalogue.swift` (core), `KeyCombo.swift`, `KeyRecorder.swift`, `KeyMenu.swift`, `MappingRowView.swift`, `Tests/TelekinCoreTests/KeyCatalogueTests.swift`
**Scope:** M

### Task 8: Stick section
**Description:** Under the layers: "Stick" section with the dead zone slider 0…100 (step 1, label "<n> %", disabled when not configured) and the circle preview (inner disc scaling with the slider, no live position).
**Acceptance criteria:**
- [ ] Slider sends SetDeadZone; value survives restart
- [ ] Preview scales with the slider
**Verification:** `make app`, manual.
**Dependencies:** 6
**Files:** `StickSection.swift`, `DevicePage.swift`
**Scope:** S

### Task 9: Add mapping and the input recording sheet
**Description:** Toolbar "+" (⌘N): connected → AddMapping then StartInputRecording; disconnected → AddMapping only. Sheet over the dimmed window (stays open on app switch): title "Press the buttons on <device>", chips filling live with "?" for the next, countdown over `recording_timeout`, free-stick warning, Cancel (Esc; reason escape/button), Set Manually (only when started from add). Cancel from add removes the new row again. Entry from the row's hover record button, `Record on Controller…` in the input menu and the context menu. Timeout and disconnect close the sheet and keep the row.
**Acceptance criteria:**
- [ ] + from connected: sheet opens, pressing a chain fills it and the row appears in its layer
- [ ] Cancel/Esc from add removes the row; from a row leaves the chain unchanged
- [ ] Set Manually keeps the empty row
- [ ] Timeout and switching the Joy-Con off close the sheet, row kept
- [ ] Everything else in the window is blocked while it runs
**Verification:** `make app`, manual with Bo (👉 + the real Joy-Con); `make test` (reducer).
**Dependencies:** 1, 7
**Files:** `InputRecordingSheet.swift`, `DevicePage.swift`, `MappingRowView.swift`, `Store.swift`
**Scope:** M

### Task 10: follow_row
**Description:** Whenever a row is created or changes layer (recording completes, Set Manually, add while disconnected, chain change): select it, scroll it into view (animated, centred), highlight with an accent tint that fades after about a second, and for a new row with no action focus the "Choose Action" placeholder (focus ring only, no Return-to-open).
**Acceptance criteria:**
- [ ] All four triggers select, scroll and highlight the row
- [ ] Focus ring only on new rows, not on layer moves
- [ ] Sorting stays immediate; the move animates
**Verification:** `make app`, manual with enough rows to scroll.
**Dependencies:** 9
**Files:** `LayerList.swift`, `MappingRowView.swift`, `DevicePage.swift`
**Scope:** M

### Task 11: Keyboard, context menu, Remove Device
**Description:** ⌫ deletes the selected row, Space toggles it, Esc cancels a recording (sheet and key recording), context menu on the selection (Record on Controller…, Record Keys…, Enable/Disable, Delete), hover controls shown for hovered and selected rows. Toolbar ellipsis menu with "Remove Device…" and a confirmation dialog (RemoveDeviceType).
**Acceptance criteria:**
- [ ] Each shortcut and menu entry acts on the selected row only
- [ ] Remove Device asks first; Cancel changes nothing
**Verification:** `make app`, manual.
**Dependencies:** 9
**Files:** `DevicePage.swift`, `LayerList.swift`, `MappingRowView.swift`
**Scope:** S

### Task 11b: Previews
**Description:** One `#Preview` per state in UI.yaml `previews` (device page: populated, row_statuses, hover_and_selected, new_row, action_key_recording, disconnected, no_permission, empty; overlay: waiting, partial, from_add, free_stick_warning; window: sidebar_mixed, general_granted, general_missing), each in light and dark. Views take plain values so previews need no store.
**Acceptance criteria:**
- [ ] Every listed id has a preview; `swift build` compiles them
- [ ] Open menus are checked by hand with Bo (input, effect, key, context menu)
**Verification:** `make app`; look at the previews in Xcode.
**Dependencies:** 5–11
**Files:** `Previews.swift`, views as needed
**Scope:** M

### Checkpoint B
- [ ] `make test` green, `make install` works
- [ ] 👉 Bo builds the yardstick layout in the new window from the real Joy-Con and uses it
- [ ] Review with Bo before Phase 4

## Phase 4: Finish

### Task 12: README and result
**Description:** README: vault path and spec commit `048aec2`, status, new *Entscheidungen* (key recorder tap, fn flag, KeyCombo representation, idle sleep, banner), open points. One `kind: result` file in the vault: what works, what's open, where it lives, the decisions the spec order settled.
**Acceptance criteria:**
- [ ] README matches the code; no old vault path
- [ ] Result file in `000 Inbox/` with the CLAUDE.md frontmatter
**Verification:** read-through; `make test`.
**Dependencies:** 1–11
**Files:** `README.md`, vault `000 Inbox/…`
**Scope:** S

### Checkpoint: Complete
- [ ] All criteria met, result file written


---

# Round 3 (spec 5dbf3dd)

### Task 13: Stick mode in the core and storage
**Description:** `StickMode` (precise | simple), `KnownDeviceType.stickMode` (new device types: precise), event `setStickMode` (requires configured), `Config.fullModeLinger` = 120 s. `settings.json` keeps version 1 and gets an optional `stickMode` per device (missing = precise). `SetDeadZone` stays; the dead zone is only used in precise.
**Acceptance criteria:**
- [ ] Reducer tests: default precise, SetStickMode only on configured types, the mode survives a storage round trip, a v1 file without the field loads as precise
- [ ] Unknown fields are still an error
**Verification:** `make test`
**Dependencies:** None
**Files:** `Model.swift`, `Reducer.swift`, `Config.swift`, `SettingsFile.swift`, tests
**Scope:** S

### Task 14: Simple-mode report decoder
**Description:** `JoyConLayout.decodeSimple(_ report:)` for report `0x3F`: pressed buttons (own bit table per side) and the hat as `StickHat` (neutral or 0–7). Right table from the 2026-10-14 measurement (byte 1: Y 08, A 01, X 02, B 04, SL 10, SR 20; byte 2: ZR 80, R 40, Plus 02, Home 10, Stick Press 08; hat in byte 3, neutral 8); the left table from the reverse-engineering notes, marked unverified in a comment.
**Acceptance criteria:**
- [ ] Tests for every right button bit and every hat value, taken from the measured log
- [ ] Reports that are not `0x3F` return nil
**Verification:** `make test`
**Dependencies:** None
**Files:** `JoyConDecoder.swift`, tests
**Scope:** S

### Task 15: Simple stick in the reducer and output
**Description:** A hat value becomes stick inputs: the four cardinal values press that direction; a diagonal keeps an already pressed neighbouring direction, else the vertical; the free stick is pressed for all 8. Continuous actions get a fixed stick vector (deflection 0.5, diagonals normalised) instead of the analog one. In the core as a pure function `StickHat → (directions, free, vector)` with the hysteresis, tested; the shell uses it when the device reports simple mode.
**Acceptance criteria:**
- [ ] Tests for the 8 values, the diagonal rule (neighbour kept, else vertical), neutral releases everything
- [ ] Mouse move and scroll use the fixed speed with a hat vector
**Verification:** `make test`; manual with Bo.
**Dependencies:** 14
**Files:** `StickHat.swift` (new), `ActionOutput.swift`, tests
**Scope:** M

### Task 16: Mode manager in the HID shell
**Description:** Per device: in precise mode full mode while used and for `fullModeLinger` after the last input, then simple (existing sleep); a `0x3F` report wakes it: its buttons (Task 14) and hat events flow at once, the stick (hat) is ignored until a `0x30` report confirms full mode, then the normal path takes over; the Home LED is switched off once after every switch Telekin triggers. In stick mode simple: request `0x3F` at connect and whenever a `0x30` report arrives, never full mode. A stick-mode change in Settings takes effect on the connected device at once.
**Acceptance criteria:**
- [ ] After idle, the first button press is processed (log shows the press and "wake → full mode")
- [ ] The stick does nothing between the wake press and the first `0x30` report
- [ ] Stick mode simple: the Joy-Con stays in `0x3F`, stick directions via the hat work, dead zone has no effect
- [ ] Log shows Home LED off after each switch
**Verification:** `make test` for the pure parts; manual with Bo (idle 2+ minutes, press, check the log).
**Dependencies:** 13, 14, 15
**Files:** `JoyConHID.swift`, `AppDelegate.swift`, `IdlePolicy.swift`
**Scope:** M

### Task 17: KeyCombo by character in the core
**Description:** `KeyCombo` = `modifiers` + `key: String` (a character, or the name of a named key: F1–F20, Esc, Return, Tab, Space, Delete, Forward Delete, Up, Down, Left, Right, Home, End, Page Up, Page Down); `label` and `caps` derived. Storage v2 and a v1 → v2 migration (named keys by key code, character keys by the label's character), the v1 file copied to `settings.v1.json` first. Pure resolver `resolve(key:modifiers:layout:)` → (key code, extra modifiers)? using a layout lookup closure (base layer, then Shift, then Option).
**Acceptance criteria:**
- [ ] Tests: the real v1 file shape migrates (F12, Return, ⇧⌘[, ⇧⌘], ⌥⌫) and the backup is written
- [ ] Resolver tests with fake layouts (US, German, no layer): Z, [, ], a character nobody types
- [ ] Named keys resolve to their fixed key code
**Verification:** `make test`
**Dependencies:** None
**Files:** `KeyCombo.swift`, `KeyCatalogue.swift`, `SettingsFile.swift`, `Model.swift`, tests (many touch KeyCombo)
**Scope:** M

### Task 18: KeyCombo in the shell
**Description:** Sending resolves the key through the current layout (`UCKeyTranslate`, as in `KeyboardLayout`); recording stores the typed character (base layer) or the named key; the key menu offers characters instead of key codes; Telekin's own output events carry a marker (`eventSourceUserData`) the recording tap ignores.
**Acceptance criteria:**
- [ ] ⌘[ recorded and sent on the current layout works; an unresolvable character is logged and not sent
- [ ] A mapped Joy-Con button pressed during key recording is not recorded
**Verification:** `make test`; manual with Bo.
**Dependencies:** 17
**Files:** `ActionOutput.swift`, `KeyRecording.swift`, `KeyboardLayout.swift`, `KeyMenu.swift`
**Scope:** M

### Task 19: Window and row UI
**Description:** Controller settings block (own view taking the `KnownDeviceType`): Stick Mode segmented control (Precise | Simple) with the help text, dead zone slider disabled in simple, preview. "Stick Press" label. Subtitle with the green dot. Keycaps: one menu per modifier (`modifier_menu` with Remove), one for the key (`key_menu`, no modifier section), a dashed keycap adds a modifier (hover control); `key_draft`: modifiers chosen before a key live in the device page state and complete with the key.
**Acceptance criteria:**
- [ ] Stick mode switches the connected Joy-Con at once; the dead zone is disabled in simple
- [ ] Each keycap menu changes only its part; a draft turns into a combination when a key is chosen and is never stored
- [ ] General and a device page have the same window chrome (snapshot side by side)
**Verification:** `make app`, snapshots, manual with Bo.
**Dependencies:** 13, 17, 18
**Files:** `ControllerSettings.swift` (new), `StickSection.swift`, `MappingRowView.swift`, `KeyMenu.swift`, `DevicePage.swift`, `SettingsView.swift`
**Scope:** M

### Task 20: Previews, README, vault
**Description:** Previews `key_draft` and `page_switch`; README (decisions, status); a `kind: result` for round 3 and a question for what the spec left open and the layout finding.
**Acceptance criteria:**
- [ ] Both previews exist and compile; snapshots show them
- [ ] README matches the code
**Verification:** `make test`, snapshots.
**Dependencies:** 13–19
**Files:** `Previews.swift`, `Snapshots.swift`, `README.md`, vault inbox
**Scope:** S

### Checkpoint R3
- [ ] `make test` green, `make install` works
- [ ] 👉 Bo: wake a sleeping Joy-Con, switch Stick Mode, record ⌘[ under another layout, compare General and a device page

## Round 4: modifier key events (spec `2a4b873`)

### Task 21: Modifier key events in the core ✅

**Description:** Pure function from a `KeyStroke` to the ordered key events for pressing and releasing it, with modifiers as own events.

**Acceptance criteria:**
- [ ] Press: modifiers in the order fn, control, option, shift, command, then the key; release: key, then modifiers reversed
- [ ] Flags per event: accumulated on press, remaining on release; key event carries all modifiers
- [ ] A stroke without modifiers yields just the key down/up
- [ ] Modifier key codes: fn 63, control 59, option 58, shift 56, command 55

**Verification:**
- [ ] Tests first (red, then green): `swift test --filter KeyStroke` (new test file or KeyStrokeTests)
- [ ] `make test` green

**Dependencies:** None

**Files likely touched:** `Sources/TelekinCore/KeyCombo.swift`, `Tests/TelekinCoreTests/KeyStrokeTests.swift`

**Estimated scope:** Small

### Task 22: Post the sequence in ActionOutput ✅

**Description:** `ActionOutput.key(_:down:)` posts the core's events: modifier events as `flagsChanged`, all with `eventMarker`, then README note.

**Acceptance criteria:**
- [ ] Holding an input mapped to ⌃⇥ keeps ⌃ down until release (events: ⌃ down, ⇥ down … ⇥ up, ⌃ up)
- [ ] Every posted event, modifiers included, carries `eventMarker`; key recording ignores them
- [ ] A tap mapping sends the full sequence in order
- [ ] README: decision and open points recorded

**Verification:**
- [ ] `make test`, `make app` build
- [ ] Event sequence checked by a probe or log (`probe/` if used), committed
- [ ] 👉 Bo: ⌃⇥ on a button in Claude Desktop keeps the overlay open while held, closes on release

**Dependencies:** Task 21

**Files likely touched:** `Sources/Telekin/ActionOutput.swift`, `Sources/Telekin/KeyRecording.swift` (if filter needs it), `README.md`

**Estimated scope:** Small

### Checkpoint R4
- [ ] `make test` green, `make app` builds
- [ ] Report committed in `reports/`

## Round 5: one source of truth for the selection (spec `d5d9cb0`)

### Task 23: Initial selection rule in the core ✅
**Description:** Pure `initialSelection(of:)` in `TelekinCore`: first connected configured, else first configured, else first detected, else nil (General).
**Acceptance criteria:**
- [ ] Tests: connected configured wins over an earlier unconnected configured; no connected → first configured; only detected → first detected; empty → nil
- [ ] Configured-but-unplugged and detected-and-connected mixes behave as the order says
**Verification:** tests first (red, then green): `swift test --filter InitialSelection`; `make test` green
**Dependencies:** None
**Files:** `Sources/TelekinCore/Selection.swift` (new), `Tests/TelekinCoreTests/InitialSelectionTests.swift` (new)
**Scope:** XS

### Task 24: One selection state in the window ✅
**Description:** `SettingsView` keeps one non-optional `selection` initialised from the rule; `current` is removed; sidebar highlight (devices and General), toolbar, title and page read it. A removed or unplugged-detected selected type resets via the same rule in one place. `showSettings` builds a fresh view per opening. README decisions.
**Acceptance criteria:**
- [ ] Opening with a connected configured type: that item is highlighted in the sidebar, titled in the window, and its page shown; same for first configured, first detected, General
- [ ] Clicking another item or "Set Up" moves highlight, title and page together
- [ ] Removing the selected device selects the rule's result, still in agreement
- [ ] No second derivation of the selection remains in `SettingsView.swift`/`Sidebar` (`grep current`)
**Verification:** `make test`; `make app`; snapshot per start case (Snapshots/Previews) shows highlight and title together; 👉 Bo: restart with a Joy-Con connected, open Settings
**Dependencies:** 23
**Files:** `SettingsView.swift`, `AppDelegate.swift`, `Previews.swift`, `Snapshots.swift` (if cases are added), `README.md`
**Scope:** S

### Checkpoint R5
- [ ] `make test` green, `make app` builds
- [ ] Report committed in `reports/`

## Follow-up: Settings opens slowly

### Task 25: Reopening does not rebuild the view ✅
**Acceptance criteria:**
- [x] Measured reopening: baseline ~10 ms, after round 5 ~430 ms, after the fix ~35 ms (`probe/settings-open-timing.py`)
- [x] The initial rule still applies on each opening (`store.settingsReopened`)
**Verification:** `make test`, release build probe.

## Follow-up: Settings title stays "Untitled"

### Task 26: Title from the first opening on ✅
**Acceptance criteria:**
- [x] On the real window (probe, app bundle): title is the page's on first opening, after switching to General, after reopen
- [x] No second writer of the title in `AppDelegate`
**Verification:** `probe/settings-title.py`; `make test`.

## Follow-up: Experiments on Settings speed (no spec change)

Task 27 (lazy rows) was reverted by `9d41d2a` and restored on Bo's say-so; this round is experiments plus one fix.

### Task 28: Experiments kept as patches under `probe/` ✅
**Acceptance criteria:**
- [x] Strip probes, flat against nested lazy list, scroll test, stick footer deferral measured; nothing of it in `Sources/`
**Verification:** `probe/README.md`, the run report.

### Task 29: Switching controllers resets the page's row selection ✅
**Acceptance criteria:**
- [x] `selection`, `keyRecordingRow`, `keyDrafts` reset when `known.deviceType` changes; switching time unchanged (~110 ms at 12 rows; `.id(type)` would cost +75 ms)
**Verification:** `make test`; switch probe.
## Follow-up: lazy rows and faster page switching

### Task 27: Lazy rows ✅
**Acceptance criteria:**
- [x] Switching between controllers and the first opening no longer grow with the number of rows (12/50/100: switch 40/50/48 ms, window step 240/236/233 ms)
- [x] P6 / follow_row on the real window: a new row at 100 rows is selected, scrolled into view and highlighted; a row moved to the last layer of 50 and 100 rows is scrolled into view and selected
- [x] Layer cards and stick section look the same (screenshots)
**Verification:** `make test`; probe modes `switch` and `follow` (app bundle, copies of the settings).

## Follow-up: Sidebar always visible (spec `eb56171`, vault `a72cb6b`)

### Task 30: Sidebar cannot be collapsed ✅
**Acceptance criteria:**
- [x] No sidebar toggle in the toolbar; the same two toolbar items on every page
- [x] Dragging the divider to the left stops at the minimum width (probe: `setPosition(0)` leaves 180 pt)
- [x] The `toggleSidebar` action is not handled (no View menu entry exists in this menu bar app)
**Verification:** `make test`; `probe/sidebar-probe.swift.txt` on the app bundle.

## Follow-up: 1.0 cut and pre-publish preparation

### Task 31: Version, copyright, license, comments, migration write ✅
**Acceptance criteria:**
- [x] `CFBundleShortVersionString` 1.0, `CFBundleVersion` = commit count written into the bundle by `make app`; `NSHumanReadableCopyright`
- [x] `LICENSE` (ISC), README sections License and Sources, Status rewritten
- [x] Protocol comments name dekuNukem's notes
- [x] A migrated settings file is written as version 2 at once (test first)
- [ ] 👉 Bo: ⌥⇥ and ⌥⇧⇥ recording on the real keyboard (`probe/key-recording-hid-tap.patch` if it fails)
**Verification:** `make test`; `plutil -p build/Telekin.app/Contents/Info.plist`.

## Follow-up: dead zone capped at 90 %, 5 % steps (snapshot a446b16)

### Task 32: Cap and clamp in the core ✅
**Description:** `Config.maxDeadZonePercent = 90`, `Config.deadZoneStepPercent = 5`. `setDeadZone` accepts `0…max` only; loading a settings file clamps a stored value above the cap to the cap; values between steps load unchanged.
**Acceptance criteria:**
- [x] Test first: `setDeadZone(…, 91)` and `100` change nothing; `90` and `0` work
- [x] Test first: file with `deadZonePercent: 100` loads as 90; `17` loads as 17
- [x] No other `100` cap on the dead zone left in `Sources/`
**Verification:** `make test`
**Dependencies:** None
**Files:** `Config.swift`, `Reducer.swift`, `SettingsFile.swift`, `Tests/TelekinCoreTests/StorageTests.swift`, a reducer test file
**Scope:** S

### Task 33: Slider 0…90 in steps of 5, also for VoiceOver ✅
**Description:** `ControllerSettings` uses the config constants: range `0…90`, setter snaps to the nearest 5 (no `step`, to avoid ticks), VoiceOver moves by 5, clamped to `0…90`.
**Acceptance criteria:**
- [x] (built, not looked at) Slider range ends at 90; dragging lands on multiples of 5
- [x] VoiceOver increment/decrement moves by 5 and stops at 0 and 90
- [x] No tick marks; label and "N percent" value unchanged
**Verification:** `make test`; `make app`; render the Stick block and look at it.
**Dependencies:** 32
**Files:** `Sources/Telekin/ControllerSettings.swift`
**Scope:** XS

### Checkpoint: after 32–33 ✅
- [x] `make test` green, `make app` builds, Stick block looks right (not looked at; see report)

### Task 34: README and report ✅
**Description:** README: dead zone range/step, the clamp and the slider decision; record spec commit `a446b16`; run report in `reports/`.
**Acceptance criteria:**
- [x] README *Entscheidungen* lists the three decisions from the plan
- [x] Report committed, with 👉 Bo: VoiceOver check
**Verification:** `git status` clean.
**Dependencies:** 33
**Files:** `README.md`, `reports/…`
**Scope:** XS

## Follow-up: battery log (snapshot 087a1ed)

### Task 35: Battery reading from a full report (core) ✅
**Description:** `BatteryReading { level: Int, charging: Bool }` and `JoyConLayout.decodeBattery(_:)`: level `(byte2 >> 5) * 2` (0, 2, 4, 6, 8), charging `byte2 & 0x10`; nil unless the report is a full report 0x30 of sufficient length.
**Acceptance criteria:**
- [x] Test first: byte `0x6e` gives level 6, not charging (value measured 2026-10-22); `0x8e`-style bytes give level 8; each of 0, 2, 4, 6, 8 decodes; `0x10` bit gives charging yes
- [x] Test first: a 0x3F report and a short report give nil
- [x] Works for both layouts (right and left)
**Verification:** `make test`
**Dependencies:** None
**Files:** `Sources/TelekinCore/JoyConDecoder.swift`, `Tests/TelekinCoreTests/BatteryTests.swift`
**Scope:** XS

### Task 36: Pure log rule (core) ✅
**Description:** `BatteryLog` value type: `mutating func record(_ entry: BatteryEntry, for: DeviceType) -> String?`-style pure rule. Entry is `.reading(BatteryReading)` or `.disconnected`. Returns the line body (`level 6, charging no` / `disconnected`) when it differs from the last entry of that device type, else nil; the caller adds time and type.
**Acceptance criteria:**
- [x] Test first: first full report after start logs; the same reading again logs nothing
- [x] Test first: a changed level, and a changed charging flag, each log once
- [x] Test first: disconnect logs; a reading after reconnect logs again even if equal to the one before the disconnect
- [x] Test first: two device types keep separate last entries
**Verification:** `make test`
**Dependencies:** 35
**Files:** `Sources/TelekinCore/BatteryLog.swift`, `Tests/TelekinCoreTests/BatteryTests.swift`
**Scope:** S

### Task 37: Write the file from the HID shell ✅
**Description:** `JoyConHID` passes every full report's `BatteryReading` and each disconnect through `BatteryLog`; a small appender writes `date  type  body` to `~/Library/Logs/Telekin/battery.log` (directory created on demand, file only appended to, URL a parameter, errors to `log()`).
**Acceptance criteria:**
- [x] Test first (appender): appends a line to a temp file, creates directory and file when missing, a second call appends and keeps the first line
- [x] Simple reports (0x3F) produce no call to the log
- [x] `make app` builds; no reducer, `AppState` or settings-file change
- [ ] 👉 Bo: with a Joy-Con connected, `~/Library/Logs/Telekin/battery.log` gets one line on connect, none while the level holds, one on disconnect (`tail -f` it)
**Verification:** `make test`; `make app`; `make run`, connect/disconnect a Joy-Con and read the file (use the real path only for the shipped app: this feature never touches `settings.json`).
**Dependencies:** 36
**Files:** `Sources/Telekin/JoyConHID.swift`, `Sources/Telekin/BatteryLogFile.swift`, `Tests/` (appender test target: if the shell has none, the appender sits in the core with a plain `URL` parameter)
**Scope:** S

### Checkpoint: after 35–37 ✅
- [x] `make test` green, `make app` builds
- [x] Nothing outside the log file, `JoyConHID`, the decoder and tests changed

### Task 38: README and report ✅
**Description:** README: battery log (path, when a line is written, format, never rotated or read), record spec commit `087a1ed`; run report in `reports/`.
**Acceptance criteria:**
- [x] README states path, line format and the two decisions (format, per-type state)
- [x] Report committed with the spec proposals/questions sections ("None." where empty)
**Verification:** `git status` clean.
**Dependencies:** 37
**Files:** `README.md`, `reports/…`
**Scope:** XS

## Follow-up: connection overlay with battery (snapshot 1.1.0, source `c61378d`)

### Task 39: Battery level and overlay rule in the core ✅
**Description:** `Config.batteryLowLevel = 2`, `overlayDuration = 4`; `KnownDeviceType.batteryLevel: Int?` (not persisted) and `batteryLow`; reset to nil on every `deviceConnected`; event `.batteryRead(DeviceType, level: Int)` and output `.showConnectionOverlay(name:, level:, low:)` per `BatteryReads`.
**Acceptance criteria:**
- [x] First read after connect (previous nil) shows the overlay whatever the level, including 8
- [x] Same level again: no output, no change
- [x] Drop to 2 or to 0 while connected shows it; drop 8→6 or a rise (2→4) does not; drop 4→2 and 2→0 do
- [x] Read for a type that is not connected or unknown: unchanged, no output
- [x] Reconnect resets the level, so the next read shows the overlay again; `batteryLow` true for 2 and 0, false for 4
- [x] Settings file stores no battery level
**Verification:** `make test` (new `OverlayTests.swift`).
**Dependencies:** None
**Files:** `Config.swift`, `Model.swift`, `Reducer.swift`, `Tests/TelekinCoreTests/OverlayTests.swift`
**Scope:** S

### Task 40: ModeMachine reads the battery once, not from the first full report ✅
**Description:** Per device: the first full report after a connect never counts as a battery read; later ones do. In stick mode simple the machine holds full mode after connect until one read was delivered, then requests simple; its full-to-simple correction is suspended only while that read is pending; `tick` repeats a lost full request (≤ 1 per second).
**Acceptance criteria:**
- [x] Precise: first full report not readable, second and later are
- [x] Simple: no `requestSimple` on full reports until the read happened; after it exactly one `requestSimple`; afterwards the old behaviour (full reports ignored, simple requested)
- [x] Simple, request lost: `tick` returns `requestFull` at most once per second until the read
- [x] Switching stick mode live cancels a pending read; existing ModeMachine tests unchanged and green
**Verification:** `make test` (`ModeMachineTests.swift`).
**Dependencies:** None (parallel to 39)
**Files:** `ModeMachine.swift`, `Tests/TelekinCoreTests/ModeMachineTests.swift`
**Scope:** S

### Checkpoint: after Tasks 39-40
- [x] `make test` green, `make app` builds
- [x] Core rules complete before any shell work

### Task 41: HID shell emits BatteryRead and runs the simple-mode read ✅
**Description:** `JoyConHID.Event.batteryRead(DeviceType, level:)` from full reports when the machine allows it (next to the battery log call); on connect in simple stick mode request full mode first; apply the machine's `requestSimple` after the read; `AppDelegate.handle` sends `.batteryRead` to the store.
**Acceptance criteria:**
- [x] Every full report with a battery that the machine allows yields exactly one event; the first after connect yields none
- [x] Simple stick mode: connect requests 0x30, one event, then 0x3F; log line still written as before
- [x] No change to input handling in either mode
**Verification:** `make test`; `make app`; `build/app.log` shows the mode sequence only if a Joy-Con is connected: not run without a device (state this in the report).
**Dependencies:** 39, 40
**Files:** `JoyConHID.swift`, `AppDelegate.swift`
**Scope:** S

### Task 42: Overlay panel and view ✅
**Description:** `ConnectionOverlay.swift`: SwiftUI pill (controller symbol, bold name, secondary "Connected"/"Battery Low", ring filled `level/8`, red when low else green, faint track, no number) in a non-activating click-through panel below the menu bar, fade in, stay 4 s, fade out; a new output replaces content and restarts the timer. `Store.perform` shows it for `.showConnectionOverlay`. `#Preview` and snapshot cases for connected (8, 4), low (2, 0), light and dark.
**Acceptance criteria:**
- [x] Snapshot PNGs show the four states, readable in light and dark
- [x] Ring fill 100/75/50/25/0 % for 8/6/4/2/0
- [x] Panel: not key, not main, ignores mouse, never activates the app (code review of the flags; run in debug build with a fake output)
- [x] Second output while showing swaps content and restarts the timer (one timer, no early close)
**Verification:** `swift build` debug, `--snapshot` PNGs viewed; `make test`; `make app`.
**Dependencies:** 39 (output type)
**Files:** `ConnectionOverlay.swift` (new), `AppDelegate.swift`, `Previews.swift`, `Snapshots.swift`
**Scope:** M

### Task 43: README and report ✅
**Description:** README: overlay behaviour, the simple-mode read, decisions, what is untested on the device (overlay position, first-report skip, simple-mode read), spec commit `c61378d`, test count; run report in `reports/`.
**Acceptance criteria:**
- [x] README updated; report committed with *Spec proposals*, *Questions*, *Worth checking* ("None." where empty)
**Verification:** `git status` clean.
**Dependencies:** 41, 42
**Files:** `README.md`, `reports/…`
**Scope:** XS

### Checkpoint: complete
- [x] `make test` green, `make app` builds, snapshots viewed, nothing outside the listed files changed

---

## Follow-up: hold full mode while a game runs (snapshot 1.1.2, source `9dea672`)

### Task 44: Game category and analog-to-hat in the core ✅
**Description:** Pure `isGameCategory(_: String?) -> Bool` (`public.app-category.games` or `public.app-category.*-games`) and `hat(fromStick: StickVector, deadZone:) -> Hat?` (outside dead zone → one of 8 45° sectors; up = away from hand).
**Acceptance criteria:**
- [x] Category: games, role-playing-games, action-games true; nil, utilities, `games-foo`, other prefixes false
- [x] Hat: inside dead zone nil; the 8 axes/diagonals give the matching hat; sector borders tested
**Verification:** `make test`
**Dependencies:** None
**Files:** `Sources/TelekinCore/SimpleMode.swift` (or new `Game.swift`), `Tests/TelekinCoreTests/*`
**Scope:** S

### Task 45: ModeMachine holds full mode while a game runs ✅
**Description:** `gameChanged(_:now:)`, game flag respected in `tick`, `receivedFull`, `batteryRead`; new `StickSource.analogAsHat` for simple stick mode held in full.
**Acceptance criteria:**
- [x] Precise: never asleep while a game runs; game start while asleep requests full; game end restarts linger then simple
- [x] Simple: game start requests full; full reports return `.analogAsHat` and no simple request; battery read does not request simple while a game runs; game end requests simple
- [x] No game: all existing tests unchanged and green
**Verification:** `make test`
**Dependencies:** 44
**Files:** `ModeMachine.swift`, `Tests/TelekinCoreTests/ModeMachineTests.swift`
**Scope:** M

### Task 46: GameWatcher and HID wiring ✅
**Description:** `GameWatcher` (NSWorkspace running apps + launch/terminate notifications, Info.plist category via core function) reporting changes of "any game running"; `JoyConHID.gameChanged` applies it to all devices; `.analogAsHat` publishes buttons plus `simpleStick(hat:previous:)` from the analog stick (dead zone of the device type); new devices start with the current flag. Log a line per change.
**Acceptance criteria:**
- [x] Launching/quitting an app with a games category flips the flag (probe with a stub app bundle under `probe/`, committed with README line)
- [x] Connect while a game runs starts in full mode and stays
- [x] Simple stick mode in full: stick gives 8 directions like before
**Verification:** `make test`; `make app`; probe run; device not available: state in report
**Dependencies:** 45
**Files:** `GameWatcher.swift` (new), `JoyConHID.swift`, `AppDelegate.swift`, `probe/*`
**Scope:** M

### Task 47: README, version and report ✅
**Description:** README (behaviour, decision list, untested on device: WoW with a real Joy-Con), spec commit `9dea672`, version 1.1.2 if the project keeps one in `Info.plist`; run report in `reports/`.
**Acceptance criteria:**
- [x] README updated; report committed (*Spec proposals*, *Questions*, *Worth checking*)
**Verification:** `git status` clean
**Dependencies:** 46
**Files:** `README.md`, `Info.plist`, `reports/…`
**Scope:** XS

### Checkpoint: complete
- [x] `make test` green, `make app` builds, probe committed, nothing outside the listed files changed

---

## Round: gamepads through GameController (snapshot 1.2.0, source `dbe3c3a`)

### Task 48: Family, stick id, input list, labels in the core ✅
**Acceptance:** old settings files load unchanged and re-save identically for Joy-Cons; a gamepad type round-trips with family; `inputs(of:)` gives the gamepad list in display order; duplicates compare `stickID`; `SetStickMode` ignored for gamepads; labels registry feeds `displayName`. **Verification:** `make test`. **Scope:** M

### Task 49: Battery in percent ✅
**Acceptance:** `batteryLowPercent = 25`; rule per spec (cross 25 once, 0 once); Joy-Con levels converted ×12.5 at the HID edge; ring fill `level/100`; previews/snapshots updated. **Verification:** `make test`, `make app`. **Scope:** M

### Task 50: Gamepad stick in the core ✅
**Acceptance:** pure per-stick dead zone + direction with hysteresis, vector scaling as Joy-Con precise. **Verification:** `make test`. **Scope:** S

### Task 51: GamepadInput (GameController) ✅
**Acceptance:** connect/disconnect events, buttons, triggers, both sticks, background events on, Joy-Cons skipped, labels registered. **Verification:** `make app`; untested on device. **Scope:** M

### Task 52: Battery for gamepads ✅
**Acceptance:** GameController battery by poll; CoreBluetooth fallback created lazily; Info.plist usage string. **Verification:** `make app`; untested on device. **Scope:** M

### Task 53: Wiring and per-stick vectors ✅
**Acceptance:** AppDelegate routes gamepad events; continuous actions use their stick's vector. **Scope:** S

### Task 54: Settings UI ✅
**Acceptance:** no stick mode row for gamepads, dead zone enabled; menus from the gamepad input list with two sticks, D-pad among buttons; chips with symbols. **Verification:** `make app`, snapshots. **Scope:** M

### Task 55: README, version 1.2.0, report ✅
### Checkpoint: complete
- [x] `make test` green, `make app` builds, report committed

---

## Round: mappings per app (snapshot 1.3.0, source `32bc95c`)

### Task 56: Apps and mappings per app in the core ✅
**Acceptance:** applies/replaced/same place/duplicates/tap_only as Spec.allium (both examples of `replaced` as tests); front app change ends what stops applying and interrupts taps; move/copy with and without replace, refused while recording or to the same scope; add/remove known app. **Verification:** `make test`. **Scope:** L

### Task 57: Settings file version 3 ✅
**Acceptance:** apps and forApp round-trip; v2 loads as all general and is kept as settings.v2.json; v1 still migrates; a mapping for an unknown app or a twice listed app is unreadable. **Verification:** `make test`. **Scope:** M

### Task 58: Edge and wiring ✅
**Acceptance:** front app at start and on activation; running Dock apps with icons; AppDelegate wires them. **Verification:** `make app`; probe for the activation notification. **Scope:** S

### Task 59: Device page per app ✅
**Acceptance:** scope bar, app view, Override, Replaced, hint, Move to/Copy to, drag, conflict alert, Remove app, stick block only under All Apps, four previews in the snapshots. **Verification:** `make app`, snapshots against the 1.2.10 run. **Scope:** L

### Task 60: README, version 1.3.0, report ✅

---

## Round: review findings of 1.3.0 (source `7dc5f1f`)

### Task 61: Core findings ✅
**Acceptance:** own app can't be added; FrontAppChanges and Keep Both tests fail without their behaviour. **Verification:** `make test`. **Scope:** S

### Task 62: UI and Edge findings ✅
**Acceptance:** remove-button wording, scope-change reset, selection cleared after move/copy, own-row-only drop with a custom type, menu identity by bundle id, front app refreshed when Settings closes. **Verification:** `make app`, snapshots against the 1.3.0 run. **Scope:** M

### Task 63: README, version 1.3.1, report ✅

---

## Round: extra modifiers (snapshot 1.4.0, source `6cf1226`)

### Task 64: Extra modifiers in the core ✅
**Acceptance:** add/remove (refused while recording, twice, for an unknown app; add configures the type); removing an app or device type removes them; they count as modifiers while they apply; tap_only; the four tests of AddExtraModifier; empty layers. **Verification:** `make test`. **Scope:** M

### Task 65: Settings file version 4 ✅
**Acceptance:** extra modifiers round-trip; v3 kept as settings.v3.json and rewritten; v1/v2 still migrate; unknown app, twice, free stick, or extras in a v3 file are unreadable. **Verification:** `make test`. **Scope:** S

### Task 66: Modifiers block and empty layer in the UI ✅
**Acceptance:** the block last in every scope (chips, x on hover, ⌫, dashed add chip with the input menu without Free and listed buttons; general ones dimmed in an app's view), the empty layer line, Remove Device counts "1 Mapping", preview `scope_modifiers` in the snapshots. **Verification:** `make app`, snapshots against 1.3.1. **Scope:** M

### Task 67: README, version 1.4.0, report ✅

---

## Round: Compatibility block, All Apps layer defect (snapshot 1.4.1, source `4af3c5c`)

### Task 68: All Apps after an app's view ✅
**Acceptance:** a snapshot of the scope change shows the defect before the fix and the general rows after it. **Verification:** snapshots. **Scope:** S

### Task 69: Compatibility block and tooltip ✅
**Acceptance:** label, row label, no help line, place in both scopes (under All Apps also below the empty state), tooltip text. **Verification:** `make app`, snapshots against 1.4.0. **Scope:** S

### Task 70: README, version 1.4.1, report ✅
