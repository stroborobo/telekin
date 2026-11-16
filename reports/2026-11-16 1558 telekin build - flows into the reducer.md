---
type: report
description: "Nothing changes for users; internally \"+\", the row to follow, the recording timeout, stick mode changes, Open at Login and Grant Access are decided by the reducer and the Store only reduces, saves, performs and publishes (version 1.2.7)."
created: 2026-11-16T15:58:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 9b379d1f1df253f110f2258c55d2cf62a099b4b1
agent: claude/claude-sonnet-5-5
---

# Result

Nothing changes for a user of 1.2.6 (version 1.2.7): stage 5 is done. The decisions of three flows moved from the Store into the reducer, a changed stick mode and the two system requests of the views are Outputs, and `make check` runs R5 for `ui` (active since this handover) and holds.

Earlier report: `reports/2026-11-16 1544 telekin build - settings and runtime state apart.md` (stage 4, 357 tests).

Commit: `c210239` refactor(core): flows into the reducer, version 1.2.7 (code, tests, README, Info.plist in one change).

Checks:
- `make test`: 386 tests pass. Before: 357. No test deleted; 29 new tests (`FlowTests`); changed tests are listed below.
- `make check`: all active rules hold, R5's `imports` rule of `ui` included (no rule is inactive any more).
- `swift build -c release --product Telekin`, `make app` and the debug build succeed.
- Starts: the debug `--snapshot <dir>` run exits 0 and writes its 40 images; all 40 are byte-identical to the images the same run wrote for 1.2.6. The normal app start was not run: it reads and writes Bo's real settings file, which `CLAUDE.md` forbids for probes.
- The settings file format is unchanged; stage 3's byte-for-byte tests pass unchanged.
- Not checked by me (by hand, as the spec says): "+" with a connected controller records and focuses "Choose Action"; Cancel removes the row, "Set Manually" keeps it; a recording left alone times out and the row stays; changing the chain's modifier scrolls to the row; a Joy-Con's stick mode switches at once; "Open at Login" toggles and stays; "Grant Access…" opens the Accessibility page; the menu bar's grant entry.

What is where:
- Events (`Reducer.swift`): `plusPressed(type, id:)` is "+" (toolbar and empty page); `setRecordingManually`; `recordingTimedOut(RecordingID)`; `openAtLoginWanted(Bool)` is what the user wants and `openAtLoginReported(Bool)` what macOS says (it was `setOpenAtLogin`); `grantAccessRequested`. `tick` is gone. The sidebar's "Add" on a detected type stays the plain `addMapping` (it never recorded or followed).
- Outputs: `followRow(id, focusAction:)` (AD-10), `startRecordingTimeout(RecordingID, after:)`, `stickModeChanged(type)`, `setLoginItem(enabled:)`, `openAccessibilitySettings`.
- `InputRecording` has an `id` (`RecordingID`: the n-th recording since the app started, counted in `AppState.recordingsStarted`, so the reducer creates no random id and compares identity, never the time) and `startedFromAdd`. Esc and Cancel of a recording with `startedFromAdd` remove its row; a timeout and a disconnect keep it; `setRecordingManually` keeps it and follows it with focus.
- `followRow` is emitted for: a completed recording (focus when `startedFromAdd`), "Set Manually" (focus), "+" on a type that isn't connected (focus), and a `setChain` that changes the modifier set of an existing row (no focus), once per event. A completed recording and a move can't come from one event, so "a completed recording wins" holds by construction (tested: the recording that gives a row new modifiers follows it once, with the recording's focus value).
- `stickModeChanged(type)` comes when `setStickMode` changes the stored mode, and when `removeDeviceType` drops a mode that was not precise (the type is read as precise again, as the old watch noticed). The same mode again, a gamepad, and a type without settings ask for nothing.
- `Store.swift`: `send` (reduce, store the state, publish `followRow` as `Follow` with its token, hand the other outputs to `perform`, save when `settings` changed) and `known`. `addMapping(to:)`, `cancelRecording`, `setManually`, `addedForRecording`, `movedLayer` and the 50 ms timer are gone. Views send events: `DevicePage`, `SettingsView` (toolbar "+", sheet Esc, Cancel, Set Manually), `GeneralPage`, `PermissionBanner`.
- Shell (`AppDelegate.swift`): the `store.perform` handler runs the new outputs; the Combine watch and `import Combine` are gone. `StatusMenu` takes an `onGrant` closure (`AppDelegate` sends `grantAccessRequested`). `GeneralPage` no longer imports ServiceManagement; no view calls `Permission`.
- README follows (version, test count, spec list, a stage 5 bullet).

## Edge lines changed

Only in when they run; the calls are as they were (AD-9):
- `AppDelegate.swift`: `hid?.stickModeChanged(for:)` moved from the sink of the Combine watch on the state into the handler of the output `stickModeChanged`. The state is already the new one when the output runs (the Store assigns it first), so the old "look again on the next turn" hop is not needed. It now runs for a real change of one type only; the watch called it for every listed type on any change of the device list (see *Worth checking*).
- `AppDelegate.swift`: `SMAppService.mainApp.register()` / `unregister()` and the `.status` read after them moved from `GeneralPage.setOpenAtLogin` into the handler of `setLoginItem`, with the same `log` on error; the report goes back as `openAtLoginReported`. The `.status` read at the start stays (only the event is renamed).
- `AppDelegate.swift`: `Permission.openSystemSettings()` moved from the click handlers of `GeneralPage`, `PermissionBanner` and `StatusMenu.grant` into the handler of `openAccessibilitySettings`.
- `AppDelegate.swift`: the recording timeout's `DispatchQueue.main.asyncAfter` moved from `Store.send` into the handler of `startRecordingTimeout`; it sends `recordingTimedOut(id)` and no longer waits the extra 50 ms.
- No file in `Sources/Telekin/Edge/` changed.

## Tests changed

Only because an event or a type they name changed, or to assert more; none deleted:
- `InputRecordingTests`: `InputRecording(...)` has the new fields (`startingInputRecordingCreatesARunningInputRecording` asserts the id `1` and `startedFromAdd == false`); two outputs lists grew: starting a recording also asks for its timeout (`startingInputRecordingEndsRunningActionsAndForgetsHeldInputs`), and a completed recording follows its row (`earlierInputsBecomeModifiersTheLastTheInput`); `.tick` became `.recordingTimedOut(RecordingID(number: 1))` in `aFinishedRecordingReportsHowItEnded`.
- `inputRecordingTimesOutAfterTenSeconds` became `inputRecordingTimesOutWhenTheShellReportsItsTimeout`. It lost its first half (a `tick` at 9.9 s changes nothing): the reducer no longer compares times, so that half has no event left to assert; `theTimeoutDoesNotLookAtTheTime` and `theTimeoutReportOfAnEarlierRecordingOfTheSameRowChangesNothing` in `FlowTests` assert the new rule in its place.
- `EditTests`: `openAtLoginIsRecorded` uses `openAtLoginReported`; `settingTheChainReplacesItAndEndsTheRunningAction` expects the `followRow` output of the moved row after the two action outputs.
- New (`FlowTests`, 29): "+" on a connected type (row, recording `startedFromAdd`, timeout asked), on a type that isn't connected (row, follow with focus), on a detected type (defaults), while another recording runs (row added, recording and outputs unchanged), on an unlisted type (nothing), the sidebar's add stays plain; Esc and Cancel remove the row of a "+" recording, leave a row-started chain, do nothing without a recording; "Set Manually" keeps the row and follows with focus, and only for a "+" recording; timeout and disconnect keep the row; a completed recording follows with focus only when "+" started it; a chain change follows only when the row moves, never during a recording or for an unknown row; the timeout is asked at every start that happens, named by id, the running recording's report cancels with reason timeout, an earlier recording's report and one without a recording change nothing, time is never compared; stick mode changed, the same mode, a gamepad and a detected type, and the removal of a simple-mode Joy-Con; Open at Login asks, only macOS's report changes the state; Grant Access asks.

# Spec proposals

None.

# Questions

None.

# Worth checking

- "With another recording running, what happens today": the row is added, the running recording and every other output stay as they are, nothing is followed (tested). One old quirk is gone: a second "+" in that state reset the Store's `addedForRecording`, so cancelling the first recording afterwards would have kept its row. Now `startedFromAdd` sits in the recording and cannot be lost. The sheet is modal, so this state should not be reachable from the window.
- The old Combine watch called `stickModeChanged(for:)` for every listed type whenever any type's mode, or the list of types, changed (a newly connected controller, an added mapping on a detected type). The output comes only for a real change (and for removing a type whose mode was not precise, which the watch also noticed since 1.2.6). I read the extra calls as noise: `ModeMachine.stickModeChanged(to:)` gets the mode the shell reads at that moment, so a call without a change had nothing to switch (not run on a device).
- The recording id is a counter in the state (`recordingsStarted`), not a random id: the spec says the reducer creates no ids, and a counter is the same for the same events in a test. It is `public internal(set)`, so only the Core changes it.
- `cancelInputRecording` carries the reason as before; the removal of a "+" row happens for every reason that comes through this event. A timeout has its own event now and a disconnect ends the recording inside the reducer, so neither can remove the row; if a later caller sent `cancelInputRecording(.timeout)` it would.
- `setRecordingManually` does nothing for a recording a row started (the button isn't shown there; the old Store method would have cancelled and followed). Stricter, not reachable.
- `setChain` now follows only when the change is applied: the old `movedLayer` also fired when the reducer refused the edit during a recording. The sheet blocks the window then.
- `Permission.granted()` and the 2 s permission timer stay in `AppDelegate`, as do the start-up reads (`SMAppService.mainApp.status`, `launchedBefore`), as the spec says.
- A `setLoginItem` output makes the shell send `openAtLoginReported` from inside the perform handler, which is a nested `Store.send`. The state is already assigned when outputs run, so the nested event reduces from the new state; not run with macOS refusing a registration.
- Wanted differences: the spec lists none; none found.
