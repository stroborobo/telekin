# Telekin - Refactoring

The task of the current run. `Telekin - Architecture.md` says where the code is
going and why, `Telekin - Architecture.json` what `make check` checks; read
both first. This document is replaced with every stage.

A refactoring run changes no behaviour: the rules of `Telekin - Spec.allium` are
the same as in the last version, only its version line changed. The settings
file keeps its format, and nothing a user sees changes.

# Stage 6: adapters and the composition root

Version 1.2.8, the last stage. Stage 5 (1.2.7) put the flows into the
reducer. What is left outside the Core and the Edge: `JoyConHID` builds its
output reports and writes the battery log itself, and `AppDelegate` decides a
few things and calls system frameworks. This stage cuts the adapters down to
their transport and leaves `AppDelegate` to wire (R4, R6, R7).

Tests come before moves (AD-2): what moves to the Core first gets a test
that holds today's result, then moves.

1. **The Joy-Con's output reports are built in the Core.** The bytes of
   output report 0x01 (packet counter, neutral rumble, subcommand) and of the
   subcommands Telekin sends (report mode 0x03 with 0x30 and 0x3F, the SPI
   read 0x10 of the stick calibration, Home LED 0x38) come from a Core
   function, with the comments that say where the bytes are from. Tests hold
   the exact bytes `JoyConHID` sends today, for both sides and with the
   packet counter wrapping. `JoyConHID` keeps the call that writes them
   (`IOHIDDeviceSetReport`) and its log line.
2. **The battery log has one writer outside `JoyConHID`.** The adapter
   reports what it reports today (a reading, a disconnect); one place in the
   shell turns that into lines (`BatteryLog`, already in the Core) and
   appends them to the file. Same file, same lines, same failure handling (a
   failed write is logged and never stops input).
3. **`JoyConHID.Device.lastModeRequest` goes.** It is written and never
   read.
4. **Decisions leave `AppDelegate` for the Core**, each with a test:
   - the dead zone that applies to a device type now (its own, the default
     for a type without settings, the recording's while an input recording
     of that type runs);
   - the stick mode that applies to a device type (precise without
     settings);
   - which stick position an action reads: the device type that owns the
     mapping and the stick its input names.
5. **The latest stick positions get their place.** A value of the Core
   holds them and answers item 4's last question; the composition root owns
   it. They stay out of the published state: they change with every report
   and would redraw Settings at report rate.
6. **System calls leave `AppDelegate` for the Edge.** The login item
   (`SMAppService`: register, unregister, status), the check of the
   Accessibility grant every two seconds, and the first-start flag in
   `UserDefaults` each belong to an adapter in `Sources/Telekin/Edge/`, moved
   with their comments. `AppDelegate` creates the adapters and the store,
   connects events and outputs, and shows the Settings window; the window
   code may move to a file of its own, unchanged.
7. **Debug probes get their own entry.** The `--snapshot` run and the
   overlay probes start from one place in `#if DEBUG` that `AppDelegate`
   only asks once; they still never open the real settings file.
8. **The other adapters**, `GamepadInput`, `BluetoothBattery`,
   `ActionOutput`, `KeyRecording`, `GameWatcher`: look for what decides or
   computes without calling its framework. Move a clear case to the Core
   with a test; list the rest in the report and leave it.
9. **From the review of 1.2.7**, tests only:
   `theSidebarsAddOnADetectedTypeIsStillOnlyAnAddMapping` also asserts the
   new row and that the type is configured; `plusPressed` on a type with a
   running action ends the action before it asks for the timeout; the same
   row recorded and completed twice in a row is followed both times.

# Limits

- Edge lines (architecture document, *Terms*) are moved, not rewritten
  (AD-9). None changes in what it calls, with which arguments, in which
  order or on which run loop; the report lists every edge line that moved
  (from, to) and every one that changed, with the reason. Callback
  registrations, context pointers, the report buffer and its lifetime stay
  exactly as they are (R6, AD-6).
- `JoyConHID.Device` stays a class if the buffer's lifetime needs it; what
  the Core remembers between reports is already a value.
- The measured workarounds stay (AD-7), among them the window's style set
  before its view and the activation order on opening.
- No view that didn't redraw on input starts to.
- `KeyRecorderField` stays as it is.
- The settings file keeps its format; stage 3's byte-for-byte tests pass
  unchanged.
- No existing test is deleted. A test may change only to assert more, or
  because a type or an event it names changed; the report lists those.
- `README.md` follows; its layout section describes the structure as it is
  after this stage.

# Accepted when

- `make test` and `make check` pass, with R7's `imports` rule of `shell`
  active (new in `Telekin - Architecture.json` with this handover: the files
  directly in `Sources/Telekin/` import only AppKit, SwiftUI, Foundation,
  Combine, os and TelekinCore); the report gives the number of tests before
  and after.
- Tests in the Core for items 1, 4 and 5 as said there; for item 2 that the
  same readings give the same lines as today.
- The debug snapshot run writes the same images as for 1.2.7, byte for byte.
- The report lists anything that could not be done without changing an edge
  line or a difference a user sees; such a change is not built but reported.
- The app builds. By hand afterwards, with real controllers, not by the
  builder: the whole smoke list of the architecture document, and "Open at
  Login" toggles and stays, the permission banner goes away when the grant
  is given.
