# Telekin - Refactoring

The task of the current run. `Telekin - Architecture.md` says where the code is
going and why, `Telekin - Architecture.json` what `make check` checks; read
both first. This document is replaced with every stage.

A refactoring run changes no behaviour: the rules of `Telekin - Spec.allium` are
the same as in the last version, only its version line changed. The settings
file keeps its format, and nothing a user sees changes.

# Stage 1: tests first

Version 1.2.3. After this stage, a Core test can go from the bytes of a
controller report to the events the reducer gets, and from an `Output` to the
key, mouse and scroll events Telekin would post, without a controller and
without posting anything. Later stages restructure this code; these tests are
what tells them whether they changed behaviour.

1. **`make check`**: a Swift script under `tools/`, Foundation only, like the
   tools there; behaviour as *Checks* in the architecture document says. The
   active rules pass.
2. **Folders `Sources/Telekin/Edge` and `Sources/Telekin/UI`**: move the
   shell's files by the terms of the architecture document: adapters and other
   files whose job is a system framework into `Edge`, views into `UI`; the
   composition root, the store, the log and `main.swift` stay. Moves only, no
   change to a file's content. A file that is both (a view that starts an event
   tap) goes where its main job is; list it in the report.
3. **`JoyConHID`**: what `received` and `publish` work out from a report and
   the device's last state (what was pressed and released, the stick, battery,
   the report mode's commands) moves into the Core as a function from values to
   values, with its logic unchanged. `JoyConHID` keeps the transport: the
   manager, the callbacks, sending, the timers.
4. **`GamepadInput`**: the same for `update`: the Core function takes a plain
   value with the gamepad's buttons and axes in place of `GCExtendedGamepad`.
5. **`ActionOutput`**: which events an `Output` turns into (key and modifier
   events with their flags and order, mouse buttons with the click count, the
   pointer and scroll deltas of a stream's tick) is worked out in the Core as
   values; `ActionOutput` turns each value into a `CGEvent` and posts it. The
   60 Hz timer and everything that reads the system (the pointer's position,
   the displays) stay in `ActionOutput`.
6. **Tests** in `TelekinCoreTests` for 3 to 5, with reports and values built
   by hand: every button of both Joy-Cons in full and simple mode, the stick
   through a full circle across the dead zone and back, a connect with its
   battery read, a gamepad's buttons, triggers and both sticks; for 5 a key
   combo held and released, a tap, a click and a double click, a drag, a mouse
   and a scroll stream.

# Limits

- Edge lines (architecture document, *Terms*) are moved at most, never
  rewritten (AD-9). If one must change, the report lists it with the reason.
- The logic that moves into the Core moves as it is: no renaming of what the
  settings file or the spec names, no merging of the Joy-Con's and the
  gamepad's stick code, no new event type shared by both adapters. Those are
  later stages.
- No existing test is deleted or weakened. A test that must change because a
  type moved is listed in the report.
- The measured workarounds stay (AD-7).
- `README.md` follows where it names files or constants that moved.

# Accepted when

- `make test` and `make check` pass; the report gives the number of tests
  before and after.
- The report lists the files moved, every edge line changed (expected: none),
  and anything that could not move unchanged, with the reason.
- The app builds and starts. Nothing is tried on a controller in this stage:
  the diff shows that the edge lines are the same.

# Later stages, not now

One event type for both adapters and one stick reader; inputs as an enum and
input labels as state; settings and runtime state apart; flows out of the store
into the reducer; the adapters cut down to their transport.
