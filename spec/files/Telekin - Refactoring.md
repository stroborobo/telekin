# Telekin - Refactoring

The task of the current run. `Telekin - Architecture.md` says where the code is
going and why, `Telekin - Architecture.json` what `make check` checks; read
both first. This document is replaced with every stage.

A refactoring run changes no behaviour: the rules of `Telekin - Spec.allium` are
the same as in the last version, only its version line changed. The settings
file keeps its format, and nothing a user sees changes.

# Stage 4: settings and runtime state apart

Version 1.2.6. Stage 3 (1.2.5) made inputs values and labels state. Today
`KnownDeviceType` holds what the user set and what is true right now in one
value, and `AppState.persistentDevices` copies the first out field by field
whenever something may have changed. This stage separates the two.

1. **Two values per device type.** Settings: what the settings file stores
   (the device type, its dead zone, its stick mode, its mappings). Runtime:
   what is true right now and never stored (connections, battery level,
   labels, held inputs, tap candidates). `AppState` holds them apart. A type
   that is only detected has runtime and no stored settings, as today.
2. **The settings value is saved as a whole.** `SettingsFile` writes and
   reads that value; "did the settings change" compares it. The
   field-by-field copy (`persistentDevices`, and its twin in
   `SettingsFile.load`) is gone, and with it the chance to forget a field.
3. **One function says which mappings apply now.** It is in the Core and gets
   the whole state (today `KnownDeviceType.activeMappings`, which knows only
   its own device type). Everything that decides what fires asks it: the
   reducer's triggers and taps, the inputs that count as modifiers, the held
   modifiers. What Settings says about a row (status, duplicates) stays a
   question to the settings.
   - Why: what applies may later depend on more than the device type. That
     is not part of this stage; build nothing for it.
4. **Views get what they show.** A view that shows settings takes settings; a
   view that shows live state takes that. What they show stays the same.

# Limits

- Stick positions stay where they are (`AppDelegate.sticks`): they change
  with every report, and in the published state they would redraw Settings
  at report rate. A later stage finds their place.
- No edge line (architecture document, *Terms*) changes. The report says so,
  or lists each one with the reason.
- No view that didn't redraw on input starts to; the measured workarounds
  stay (AD-7).
- The settings file keeps its format: stage 3's tests that write a file back
  byte for byte pass unchanged. The order of a mapping's modifiers in the
  file is not part of that promise (they are a set, and the order varied
  before); it stays as it is.
- The reducer's rules don't change: its tests change only where a type they
  name changed.
- No existing test is deleted. A test may change only to assert more, or
  because a type it names changed; the report lists those.
- `README.md` follows.

# Accepted when

- `make test` and `make check` pass; the report gives the number of tests
  before and after.
- Tests in the Core: a change to a runtime value alone (a connect, a held
  input, a battery read, labels) leaves the settings value equal; each
  change to a setting changes it; the function of item 3 for a type with
  enabled, disabled, incomplete and invalid rows.
- The debug snapshot run writes the same images as for 1.2.5, byte for byte.
- The app builds. By hand afterwards, not by the builder: change a dead zone
  and a mapping, quit, start again, both are still there; a connected device
  shows its connection and battery; a mapping with a modifier fires, and the
  modifier's own tap fires.

# Later stages, not now

Flows out of the store into the reducer; the adapters cut down to their
transport.
