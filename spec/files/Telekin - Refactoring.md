# Telekin - Refactoring

The task of the current run. `Telekin - Architecture.md` says where the code is
going and why, `Telekin - Architecture.json` what `make check` checks; read
both first. This document is replaced with every stage.

A refactoring run changes no behaviour: the rules of `Telekin - Spec.allium` are
the same as in the last version, only its version line changed. The settings
file keeps its format, and nothing a user sees changes.

# Stage 5: flows into the reducer

Version 1.2.7. Stage 4 (1.2.6) separated settings and runtime state. Today the
Store decides parts of three flows itself (`addMapping(to:)`,
`cancelRecording`, `setManually`, `addedForRecording`, `Follow`, `movedLayer`,
the timer behind the recording timeout), a Combine watch in `AppDelegate`
notices a changed stick mode, and two views call macOS. This stage puts the
decisions into the reducer (R3, R4) and takes the system calls out of the
views (R5).

1. **"+" is one event.** The reducer decides what it does: add the mapping,
   and with the device type connected start its input recording, remembering
   that "+" started it. Cancel (Esc or the button) of such a recording removes
   the new row; "Set Manually" keeps it; a timeout or a disconnect keeps it
   (`Telekin - UI.yaml`, `toolbar.add` and `input_recording_overlay`). The
   mapping's id still comes with the event; the reducer creates no ids.
2. **The row to follow is decided in the Core** (`Telekin - UI.yaml`,
   `layers.follow_row`): which row, and whether "Choose Action" gets the
   focus. It leaves the reducer as an `Output` (AD-10); the Store only
   publishes it for the list, with the token that makes the same row count
   again. The cases stay exactly today's: a completed recording (focus when
   "+" started it), "Set Manually", "+" on a device type that isn't
   connected, a chain change that moves the row into another layer (no
   focus); a completed recording wins over a moved row.
3. **The recording timeout is an `Output` and an `Event`** (architecture
   document, *Terms*): the reducer asks for it when a recording starts, the
   shell reports it back naming the recording, and the reducer compares that
   identity, never the time. `tick` and the extra 50 ms are gone.
4. **A changed stick mode is an `Output`.** The shell switches the connected
   Joy-Con's report mode when it arrives; the Combine watch on the state is
   gone.
5. **Views call no system API (R5).** "Open at Login" sends an event with
   what the user wants; the reducer asks for it with an `Output`; the shell
   registers or removes the login item and reports what macOS says, which the
   state holds as today. "Grant Access…" is an event and an `Output`, too.
   `GeneralPage` no longer imports ServiceManagement, and no view calls
   `Permission`.
6. **The Store only reduces, saves, performs and publishes.** It has no
   methods that send more than one event, and no state of its own that a
   decision depends on.

# Limits

- Edge lines (architecture document, *Terms*) that may change, each only in
  when it runs: `hid?.stickModeChanged(for:)` (on the `Output` instead of the
  watch; the state is already the new one when an `Output` is performed),
  `SMAppService.mainApp.register()` / `unregister()` / `.status` and
  `Permission.openSystemSettings()` (moved out of the views, called on the
  `Output`), and the timer of the recording timeout. The calls themselves
  stay as they are (AD-9). The report lists every edge line changed, with the
  reason.
- Checking the permission every two seconds, the login item's status read at
  the start and the rest of `AppDelegate` stay; the next stage slims it.
- `KeyRecorderField` stays as it is.
- Stick positions stay in `AppDelegate.sticks`.
- No view that didn't redraw on input starts to; the measured workarounds
  stay (AD-7), among them the two-step follow scroll.
- The settings file keeps its format; stage 3's byte-for-byte tests pass
  unchanged.
- No existing test is deleted. A test may change only to assert more, or
  because a type or an event it names changed; the report lists those.
- `README.md` follows.

# Accepted when

- `make test` and `make check` pass, with R5's `imports` rule of `ui` active
  (switched on in `Telekin - Architecture.json` with this handover); the
  report gives the number of tests before and after.
- Tests in the Core, one per flow and per decision (R4):
  - "+" on a connected type adds the row and starts its recording; on a type
    that isn't connected it adds the row and follows it with focus; with
    another recording running, what happens today;
  - cancel of a recording that "+" started removes the row, cancel of one a
    row started leaves the chain; "Set Manually" keeps the row and follows it
    with focus; timeout and disconnect keep the row;
  - a completed recording follows the row, with focus only when "+" started
    it; a chain change that moves the row follows it without focus; one that
    doesn't move it follows nothing;
  - the timeout: a recording's start asks for it; the report for the running
    recording cancels it with reason timeout; the report for an earlier
    recording changes nothing;
  - a changed stick mode asks the shell to switch; setting the same mode
    again, or one on a type that can't have it, asks for nothing;
  - "Open at Login" and "Grant Access…" ask the shell; what macOS reports
    back is what the state holds.
- The debug snapshot run writes the same images as for 1.2.6, byte for byte.
- The report lists anything that could not be done without a difference a
  user sees; such a difference is not built but reported.
- The app builds. By hand afterwards, not by the builder: "+" with a
  connected controller records and focuses "Choose Action"; Cancel removes
  the row, "Set Manually" keeps it; a recording left alone times out and the
  row stays; changing the chain's modifier scrolls to the row; a Joy-Con's
  stick mode switches at once; "Open at Login" toggles and stays; "Grant
  Access…" opens the Accessibility page.

# Later stages, not now

The adapters cut down to their transport; `AppDelegate` only wires.
