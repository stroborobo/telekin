# Telekin - Refactoring

The task of the current run. `Telekin - Architecture.md` says where the code is
going and why, `Telekin - Architecture.json` what `make check` checks; read
both first. This document is replaced with every stage.

A refactoring run changes no behaviour: the rules of `Telekin - Spec.allium` are
the same as in the last version, only its version line changed. The settings
file keeps its format, and nothing a user sees changes. Where a stage makes
the code keep a rule it didn't keep before, the stage names that difference
under *Wanted differences*; there are no others.

# Stage 3: inputs as values, labels as state

Version 1.2.5. Stage 2 (1.2.4) left one device event and one stick reader.
This stage makes an input say what it is (AD-5) and takes the last global
state out of the Core (R2, AD-4).

1. **`Input` becomes an enum.** Its cases say what an input is: a button, a
   direction of a stick, a free stick, and for a stick input which stick. No
   code finds out what an input is by comparing its name or a part of it
   (today among others: `"Stick press"` in `Menus.swift` and `displayName`,
   `id.hasPrefix("Left")` in `DeviceLabels`, the search through
   `StickDirection.allCases` in `symbol(of:on:)`). A table from a button's
   key to its label or symbol is data and stays a table.
2. **The settings file keeps its format** (AD-5): an input is written with the
   same `name`, `stick` and `stickID` values as today, `stickID` only for
   gamepads. A file written by 1.2.4 loads to the same mappings, and saving
   it again writes the same bytes. Check the repo's history for the input
   names earlier versions wrote: each still loads.
3. **Modifiers get a type that can't hold a free stick** (spec invariant
   `FreeStickNeverModifier`); a mapping's modifiers use it.
4. **Input labels and symbols are state** per device type (AD-4): part of
   `AppState`, set by an `Event` when a device connects. `DeviceLabels.shared`
   is gone; whatever shows a label or symbol gets it from the state. Labels
   are not written to the settings file.
   - Kept from today: a key nobody described shows as itself; a configured
     gamepad that isn't connected shows its keys until it connects; labels
     stay known after a disconnect, until Telekin quits.
5. **The Core describes a device type's inputs** for whoever shows them: the
   list, the labels and symbols, and the sections of the input menu (the
   buttons; per stick its directions, the free stick, its press).
   `Menus.swift` renders that description and no longer branches by family.
   The menu a user sees stays the same item for item: titles, order,
   symbols, the checkmark, what `excluded` and `allowFree` leave out.
6. **`README.md`** follows. One sentence there is wrong apart from this
   stage: "The gamepad support (1.2.0) has never run". It has: buttons and
   sticks of an Elite 2 worked on 15 November 2026 (build 205) and again
   with 1.2.3. Correct that sentence; the list "Untested on a device" stays.
7. **Left from stage 2's review**, tests only: the helpers that compare
   stick events (`sampleIs` in `GamepadReportTests`, `same` in
   `JoyConReportTests`) also compare the device type; the stick reader gets
   tests at its exact boundaries: a magnitude equal to the dead zone and
   equal to the release threshold, an axis exactly 25 % stronger than the
   held one, the exact diagonal.

# Wanted differences

Only these; each makes the code keep what the spec or the architecture
already says.

- A settings file whose modifier is a free stick no longer loads: it is
  treated like a file with an unknown field (moved aside, never overwritten,
  reported). Telekin never wrote such a file; only an edited one has it.
- The same holds for an input no version of Telekin wrote: a `stick` value
  that doesn't fit its `name` or `stickID`.
- Labels are per device type: with two different gamepad types connected,
  each shows its own labels. Today the one connected last sets the labels of
  both.

# Limits

- Edge lines (architecture document, *Terms*) that may change: in
  `GamepadInput`, only the line that hands the labels on at connect (an
  event instead of the registry). Reading the labels from GameController
  stays as it is. The report lists every edge line changed, with the reason.
- Labels change only when a device connects. Putting them into the state must
  not make a row or a page redraw on input; the measured workarounds stay
  (AD-7), among them the rows that don't see live input and no view rebuild
  on reopening Settings.
- The other places that ask for a device type's family stay
  (`ControllerSettings`, the reducer's stick mode): they are about what a
  family can do, not about what an input is.
- Settings and runtime state stay together; put the labels where a later
  stage can move them with the other runtime state.
- No existing test is deleted. A test may change only to assert more, or
  because a type it names changed; the report lists those.

# Accepted when

- `make test` and `make check` pass, with R2's `@unchecked Sendable` rule
  active (switched on in `Telekin - Architecture.json` with this handover);
  the report gives the number of tests before and after.
- Tests, all in the Core:
  - a settings file holding every input of both Joy-Cons and of a gamepad,
    as 1.2.4 writes it, loads and is written back byte for byte;
  - a file with a free stick as modifier is refused, and so is one with an
    input that doesn't fit;
  - the input menu's description for a Joy-Con and for a gamepad, item for
    item, with and without `allowFree` and with an excluded input;
  - labels: a described key shows the device's label and symbol, an
    undescribed one shows itself, two gamepad types keep their own.
- The report lists every edge line changed and anything that could not be
  done without a difference beyond *Wanted differences*; such a difference
  is not built but reported.
- The app builds. By hand afterwards, not by the builder: the mappings are
  all there after the update; chips and symbols of a Joy-Con and of a
  gamepad look as before; the input menu of each; a mapping with a modifier
  fires; recording an input.

# Later stages, not now

Settings and runtime state apart; flows out of the store into the reducer;
the adapters cut down to their transport.
