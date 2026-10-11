# Telekin: tasks

Commands (all inside `apps/telekin/`): `make test` (swift test), `make app` (build + bundle + sign), `make install` (copy to /Applications), `make run` (open the app, log to `build/app.log`).

## Phase 1: Risky foundations

### Task 1: Walking skeleton ✅
**Description:** Package with `TelekinCore`, `Telekin` and tests; `main.swift` with an explicit `main()`; `NSStatusItem` with Settings (empty window for now), About, Quit; LSUIElement bundle; Makefile with `test`, `app`, `install`, `run`; README and `.gitignore` for `build/` and `.build/`.
**Acceptance criteria:**
- [ ] `make app` produces `build/Telekin.app`, signed with "Apple Development" (`codesign -dv` shows the team)
- [ ] The menu bar shows the icon; About and Quit work; no Dock icon
- [ ] `make install` puts it into `/Applications` and it starts from there
**Verification:** `make test` (one placeholder test passes), `make app`, manual: menu opens.
**Dependencies:** None
**Files:** `Package.swift`, `Sources/Telekin/main.swift`, `Sources/TelekinCore/`, `Tests/TelekinCoreTests/`, `Info.plist`, `Makefile`, `README.md`
**Scope:** M

### Task 2: Read the Joy-Con ✅
**Description:** `JoyConDecoder` (pure): device type by product ID, button table for (R) upright, stick calibration-free centre handling, dead zone, stronger-axis rule, free stick pressed outside the dead zone, analog vector. HID shell: `IOHIDManager` on vendor `0x057E`, non-exclusive, sends `0x03 0x30` on every match, reads `0x30` reports, emits connect/disconnect and pressed/released into a log.
**Acceptance criteria:**
- [ ] Decoder tests: each button bit, each direction, diagonal → stronger axis only, inside dead zone → nothing, free stick pressed/released
- [ ] With the app running, every right-Joy-Con button (incl. R, ZR, stick click, Home) and all four directions appear in `build/app.log` as pressed/released; free stick logs a vector
- [ ] Switch the Joy-Con off (Sync) and on: disconnect and connect logged, full mode again
**Verification:** `make test`; manual with Bo (👉 press everything, then reconnect).
**Dependencies:** 1
**Files:** `Sources/TelekinCore/JoyConDecoder.swift`, `Sources/Telekin/JoyConHID.swift`, `Tests/TelekinCoreTests/JoyConDecoderTests.swift`, `main.swift`
**Scope:** M

### Task 3: Core reducer for triggering ✅
**Description:** Types from the spec (DeviceType, Input, Action, Effect, KnownDeviceType, Mapping with `is_complete/is_valid/is_active/has_twin/status`, HeldInput, TapCandidate, RunningAction) and `reduce` for DeviceConnects/Disconnects, InputPressedAsModifier/AsTrigger, InputReleased, MappingStopsBeingActive, AppQuits.
**Acceptance criteria:**
- [ ] Tests for the spec's ZR example: ZR+A → F5 held while A held; ZR tapped < 0.3 s → F12 tapped; ZR held → nothing; tap interrupted by another press → nothing
- [ ] Tests: twins both fire; status incomplete/invalid/duplicate/ok incl. key_combo without keys = incomplete; disconnect to 0 ends running actions and clears held/taps, removes unconfigured type
- [ ] Invariants checked in tests: connected_count ≥ 0, running actions only for active mappings
**Verification:** `make test`
**Dependencies:** 1
**Files:** `Sources/TelekinCore/Model.swift`, `Sources/TelekinCore/Reducer.swift`, `Tests/TelekinCoreTests/TriggerTests.swift`, `Tests/TelekinCoreTests/MappingStatusTests.swift`
**Scope:** M

### Checkpoint A
- [ ] `make test` green, app builds
- [ ] 👉 Bo: every button and direction shows up in the log
- [ ] Review with Bo before Phase 2

## Phase 2: First end-to-end path (dictation)

### Task 4: Settings window and storage ✅ (UI checked at Checkpoint B)
**Description:** Settings window (SwiftUI in `NSHostingController`): sidebar with configured types first, detected below, connected marker; detail with dead zone placeholder, mapping rows (enabled toggle, empty chain/action, status colour), Add/Remove mapping. Reducer: AddMapping, SetMappingEnabled, RemoveMapping. Storage: JSON load/save atomic, broken file moved aside.
**Acceptance criteria:**
- [ ] Connecting the Joy-Con lists it under "detected"; Add mapping moves it to "configured"
- [ ] Rows survive a restart; detected-only types don't
- [ ] Storage tests: round trip; broken file → moved aside, empty state, error reported
**Verification:** `make test`; manual: add rows, quit, start, rows still there.
**Dependencies:** 2, 3
**Files:** `Sources/Telekin/SettingsWindow.swift`, `Sources/Telekin/SettingsView.swift`, `Sources/TelekinCore/Storage.swift`, `Sources/TelekinCore/Reducer.swift`, `Tests/TelekinCoreTests/StorageTests.swift`
**Scope:** M

### Task 5: Chain by dropdowns, key recorder, keys reach macOS ✅ (manual check at Checkpoint B)
**Description:** Row editor: modifier multi-select and input dropdown from the device type's input list (also while disconnected); effect picker; recorder field for key_combo (shows `⌘⇧F12`). Reducer: SetChain, AssignAction (block while detection runs). Output shell: CGEvent key down/up/tap to `.cghidEventTap`. Wire HID → reducer → output.
**Acceptance criteria:**
- [ ] Modifiers shown stacked above the input; invalid row red, duplicate yellow, incomplete shows nothing
- [ ] Mapping "A → F12" starts dictation in Claude Code; "X → Return" sends
- [ ] Changing A to B in the dropdown works on the next press, no restart
**Verification:** `make test` (SetChain/AssignAction end running actions); manual Checkpoint B flow.
**Dependencies:** 4
**Files:** `Sources/Telekin/MappingRowView.swift`, `Sources/Telekin/KeyRecorder.swift`, `Sources/Telekin/ActionOutput.swift`, `Sources/TelekinCore/KeyCombo.swift`, `Sources/TelekinCore/Reducer.swift`
**Scope:** M

### Task 6: Permission ✅ (manual check at Checkpoint B)
**Description:** Reducer: AppStarts, PermissionChanges. Shell: first-start flag, probe every 2 s (no-op event tap), prompt in Settings with button to the deep link, dismissable; menu warning entry on top and warning icon while missing.
**Acceptance criteria:**
- [ ] First start opens Settings; without permission the prompt shows and can be dismissed, Settings stay usable
- [ ] Revoking the grant in System Settings shows the warning within a few seconds; granting removes it, no restart
- [ ] Reducer tests for AppStarts and PermissionChanges
**Verification:** `make test`; 👉 manual with Bo toggling the grant.
**Dependencies:** 5
**Files:** `Sources/Telekin/Permission.swift`, `Sources/Telekin/StatusMenu.swift`, `Sources/Telekin/SettingsView.swift`, `Sources/TelekinCore/Reducer.swift`
**Scope:** S–M

### Checkpoint B
- [ ] 👉 Bo, from an empty settings file: set up F12 and Return, dictate and send in Claude Code, change a button and use it right away
- [ ] Commit the draft before Bo tests (AGENTS.md)

## Phase 3: The rest of the yardstick

### Task 7: Chain detection ✅
**Description:** Reducer: StartDetection (ends running actions, clears held and taps), DetectionCompletes, CancelDetection, DetectionTimesOut (completion wins at the same instant), disconnect cancels. Chain recogniser (pure): inputs in press order until all released; one direction → that direction, several → free stick. Overlay blocking the window, Cancel button, Escape.
**Acceptance criteria:**
- [ ] Recogniser tests: "ZR, then A" → modifiers {ZR}, input A; stick up only → up; up then left → free stick
- [ ] Timeout after 10 s, Escape, Cancel and switching the Joy-Con off all close the overlay without changing the row
- [ ] No action fires while detection runs
**Verification:** `make test`; manual.
**Dependencies:** 5
**Files:** `Sources/TelekinCore/ChainRecogniser.swift`, `Sources/TelekinCore/Reducer.swift`, `Sources/Telekin/DetectionOverlay.swift`, `Tests/TelekinCoreTests/DetectionTests.swift`
**Scope:** M

### Task 8: Stick directions and dead zone ✅
**Description:** Directions as trigger inputs end to end (decoder already from Task 2); dead zone slider per configured type (SetDeadZone, 0–100), applied live.
**Acceptance criteria:**
- [ ] "Stick up → ⌘]" style mappings fire once per push
- [ ] Changing the dead zone changes when a direction counts as pressed, without restart
**Verification:** `make test` (SetDeadZone bounds); manual.
**Dependencies:** 5
**Files:** `Sources/Telekin/SettingsView.swift`, `Sources/TelekinCore/Reducer.swift`, `Sources/Telekin/App.swift`
**Scope:** S

### Task 9: Mouse clicks and movement ✅ (manual check at Checkpoint C)
**Description:** left_click/right_click/middle_click: down on start, up on end (drag works), click on tap. mouse_move: stream at ~60 Hz while the free stick is pressed, speed growing with deflection (curve frei, in README).
**Acceptance criteria:**
- [ ] Holding a click input while moving the free stick drags a window; middle click opens a link in a new tab
- [ ] Small deflection moves precisely, full deflection crosses the screen in about a second
**Verification:** manual; `make test` for the speed curve.
**Dependencies:** 8
**Files:** `Sources/Telekin/ActionOutput.swift`, `Sources/TelekinCore/StickCurve.swift`, `Tests/TelekinCoreTests/StickCurveTests.swift`
**Scope:** S–M

### Task 10: Scroll and Mission Control ✅ (manual check at Checkpoint C)
**Description:** scroll: stream scroll-wheel events from the free stick, stick up = content up regardless of natural scrolling. mission_control: open the Mission Control app.
**Acceptance criteria:**
- [ ] Scrolls a Claude Code session up and down, both natural scrolling settings
- [ ] Mission Control opens from a button with the system shortcut disabled
**Verification:** manual.
**Dependencies:** 9
**Files:** `Sources/Telekin/ActionOutput.swift`
**Scope:** S

### Checkpoint C
- [ ] 👉 Bo: the whole yardstick with buttons only (dictation, send, scroll, switch sessions, delete dictated text)
- [ ] Commit before testing

## Phase 4: Finish

### Task 11: Open at login, Quit, remove device type ✅ (manual check pending)
**Description:** SetOpenAtLogin checkbox (off by default, `SMAppService`); Quit ends all running actions before exit; RemoveDeviceType with confirmation.
**Acceptance criteria:**
- [ ] Checkbox on → app starts after logout/login
- [ ] Quitting while a key is held leaves nothing pressed
- [ ] Remove device type asks first, deletes its rows, keeps it listed while connected
**Verification:** `make test` (AppQuits, RemoveDeviceType); manual.
**Dependencies:** 6
**Files:** `Sources/Telekin/SettingsView.swift`, `Sources/Telekin/main.swift`, `Sources/TelekinCore/Reducer.swift`
**Scope:** S

### Task 12: Left Joy-Con, README, result
**Description:** Verify (L) product ID and bit table with Bo's left Joy-Con, fix the table if needed; README (goal, status, Entscheidungen, spec commit, install); `kind: result` file to the vault.
**Acceptance criteria:**
- [ ] 👉 Bo: the left Joy-Con appears as its own type, all buttons and directions log correctly
- [ ] README complete; result file in `000 Inbox/`
**Verification:** manual.
**Dependencies:** all
**Files:** `Sources/TelekinCore/JoyConDecoder.swift`, `README.md`
**Scope:** S
