# Telekin - Refactoring

The task of the current run. `Telekin - Architecture.md` says where the code is
going and why, `Telekin - Architecture.json` what `make check` checks; read
both first. This document is replaced with every stage.

A refactoring run changes no behaviour: the rules of `Telekin - Spec.allium` are
the same as in the last version, only its version line changed. The settings
file keeps its format, and nothing a user sees changes.

# Stage 2: one device event, one stick reader

Version 1.2.4. Stage 1 (1.2.3) moved the adapters' logic into the Core and is
accepted. This stage removes what exists twice there.

1. **Tighten stage 1's tests first**, in a commit of their own, before any
   other change; they are what tells this stage whether it changed behaviour.
   A test asserts the concrete values (inputs, key codes, flags, order,
   deltas), never only a count, and never inside a condition that may not
   hold. Found in the review:
   - `ActionEventTests`: the tap test checks neither key code, flags nor the
     order of the modifier events; the two-streams test only counts. Missing:
     a tap of a mouse button, left before right when both are held, the click
     count reset when the button changes, the boundary of the double click's
     distance, the scroll remainder carried across ticks, and that resetting
     the pointer's remainder leaves the scroll remainder alone.
   - `GamepadReportTests`: several tests assert only counts (the dead zone,
     the stick across the dead zone, two buttons); the circle test's order
     check is conditional; the order of left stick, right stick and presses
     within one sample is never asserted.
   - `JoyConReportTests`: the helper drops `batteryRead`, so its place among
     the other events is never asserted; the game-hold test passes silently
     when its last event is no stick event; the circle test's order check is
     conditional.
2. **One `DeviceEvent`** in the Core replaces `JoyConHID.Event`,
   `JoyConReportEvent` and `GamepadReportEvent`. `.stick` and `.stickOf`
   become one case; the Joy-Con's one stick gets an id. That id is internal:
   the settings file still writes `stickID` only for gamepads.
3. **One stick reader**: dead zone, release band, direction hysteresis and
   the scaling of the vector exist once in the Core; the Joy-Con's decoding
   and the gamepad's reading both use it.
4. **One dead-zone closure**: the two near-identical closures in `AppDelegate`
   become one.

# Limits

- The order of events within one report stays as it is today; the tightened
  tests assert it.
- Edge lines (architecture document, *Terms*) that may change: only the lines
  in `JoyConHID`, `GamepadInput` and `AppDelegate` that pass an event on, for
  the event's new type. No callback registration, context pointer, run loop
  mode, timer, send or `CGEvent` line changes (AD-9). The report lists every
  edge line changed, with the reason.
- No existing test is deleted. A test may change only to assert more, or
  because a type it names was merged; the report lists those.
- Inputs stay as they are (their names, `Input`'s shape); settings and runtime
  state stay together. Those are later stages.
- The measured workarounds stay (AD-7).
- `README.md` follows where it names what was merged.

# Accepted when

- `make test` and `make check` pass; the report gives the number of tests
  before and after.
- The report lists every edge line changed and anything that could not be
  merged without a difference in behaviour, with the reason; such a
  difference is not built but reported.
- The app builds and starts. By hand afterwards, not by the builder: a button
  sends its key, the stick moves the pointer, a gamepad button, a gamepad
  stick.

# Later stages, not now

Inputs as an enum and input labels as state; settings and runtime state apart;
flows out of the store into the reducer; the adapters cut down to their
transport.
