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
- [ ] Result file in `000 Inbox/` with the AGENTS.md frontmatter
**Verification:** read-through; `make test`.
**Dependencies:** 1–11
**Files:** `README.md`, vault `000 Inbox/…`
**Scope:** S

### Checkpoint: Complete
- [ ] All criteria met, result file written
